import copy
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from topology import discover, validate
from transport import local
from interfaces import resolve, vlan_present
from daemons import daemon_rows, REQUIRED
from database import app_classification
from stp import graph, evaluate, bridge_id, kernel_state, normalized_state
from connectivity import movement
from health import Health
from report import render
from types import SimpleNamespace


def fixture():
    nodes = [dict(name=n, transport='docker', container=n) for n in ('a','b','c')]
    links = [[dict(node='a',port='eth1'),dict(node='b',port='eth1')],
             [dict(node='b',port='eth2'),dict(node='c',port='eth1')],
             [dict(node='a',port='eth2'),dict(node='c',port='eth2')]]
    topology = dict(nodes=nodes, links=links, source='fixture', kind='manual')
    bids = {n:'800000000000000'+str(i+1) for i,n in enumerate(('a','b','c'))}
    switches = {}
    for n in ('a','b','c'):
        rootport = {'a':'NA','b':'Ethernet0','c':'Ethernet4'}[n]
        cfg = {'STP|GLOBAL':{'mode':'pvst'}, 'STP_VLAN|Vlan100':{'enabled':'true'}, 'VLAN|Vlan100':{'vlanid':'100'}}
        appl = {'STP_VLAN_TABLE:Vlan100':dict(bridge_id=bids[n],root_bridge_id=bids['a'],root_port=rootport)}
        state = {}
        links_data = [dict(ifname='Bridge',ifindex=10,linkinfo=dict(info_kind='bridge',info_data=dict(vlan_filtering=1)))]
        bl, vl, maps = [], [], {}
        for i, logical in enumerate(('Ethernet0','Ethernet4')):
            source = 'eth'+str(i+1)
            maps[source] = dict(source=source,sonic=logical,linux=logical)
            cfg['PORT|'+logical] = dict(lanes=str(i+1),admin_status='up',mtu='9100')
            cfg['VLAN_MEMBER|Vlan100|'+logical] = dict(tagging_mode='untagged')
            state['PORT_TABLE|'+logical] = dict(state='ok',netdev_oper_status='up',admin_status='up',mtu='9100')
            links_data.append(dict(ifname=logical,ifindex=i+1,master='Bridge',flags=['UP','LOWER_UP'],
                                   operstate='UP',mtu=9100,address='02:00:00:00:00:0'+str(i)))
            bl.append(dict(ifname=logical,master='Bridge',state='forwarding'))
            blocked = n=='c' and logical=='Ethernet0'
            vl.append(dict(ifname=logical,vlans=[] if blocked else [dict(vlan=100,flags=['PVID','Egress Untagged'])]))
            appl['STP_VLAN_PORT_TABLE:Vlan100:'+logical] = dict(port_state='BLOCKING' if blocked else 'FORWARDING',
                    desig_bridge=bids[n] if rootport!=logical and not blocked else bids['a'],path_cost='20000',priority='128')
        procs = '\n'.join(str(i+10)+' '+p for i,p in enumerate(REQUIRED+['stpd','stpmgrd']))
        data = dict(hostname=n,version='test',kernel='test', tools={x:'/bin/'+x for x in ('ip','bridge','tc')},
                    processes=dict(stdout=procs), links=links_data,addresses=[],bridge_links=bl,vlans=vl,fdb=[],qdiscs=[],
                    services=dict(returncode=0,stdout=''),supervisors={'local':dict(stdout='\n'.join(p+' RUNNING pid 1' for p in REQUIRED))},
                    logs={},containers=[],netdev_sysfs={},files={'/usr/share/sonic/hwsku/lanemap.ini':'eth1:1\neth2:2'},
                    db={db:dict(ping=True,size=len(entries),entries=entries,separator=sep,keys=list(entries))
                        for db,entries,sep in [('CONFIG_DB',cfg,'|'),('STATE_DB',state,'|'),('APPL_DB',appl,':'),('ASIC_DB',{},':')]})
        switches[n]=SimpleNamespace(node=next(x for x in nodes if x['name']==n),data=data,mappings=maps)
    return topology, switches


class TopologyTests(unittest.TestCase):
    def test_triangle_required(self):
        t,_=fixture(); validate(t)
        t['links'].pop()
        with self.assertRaises(ValueError): validate(t)

    def test_duplicate_endpoint(self):
        t,_=fixture(); t['links'][2][0]['port']='eth1'
        with self.assertRaises(ValueError): validate(t)

    def test_unknown_node(self):
        t,_=fixture(); t['links'][0][0]['node']='other'
        with self.assertRaises(ValueError): validate(t)

    def test_gns3_adapters_not_example_numbers(self):
        t,_=fixture()
        d={'project_id':'id','topology':dict(nodes=[dict(name='sonic-'+n['name'],node_id=n['name'],node_type='qemu',console=5000+i)
                                                  for i,n in enumerate(t['nodes'])],
            links=[dict(nodes=[dict(node_id=e['node'],adapter_number=int(e['port'][3:])+5,port_number=0) for e in pair])
                   for pair in t['links']])}
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/'lab.gns3';p.write_text(json.dumps(d)); result=discover(p)
        self.assertEqual(result['links'][0][0]['port'],'eth6')

    def test_containerlab_names_and_hosts(self):
        d=dict(name='lab',topology=dict(nodes={n:{'kind':'sonic-vs'} for n in ('a','b','c')},links=[
            dict(endpoints=['a:eth1','b:eth1']),dict(endpoints=['b:eth2','c:eth1']),dict(endpoints=['a:eth2','c:eth2']),
            dict(endpoints=['a:eth3','h1:eth1'])]))
        d['topology']['nodes']['h1']={'kind':'linux'}
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/'lab.json';p.write_text(json.dumps(d)); result=discover(p)
        self.assertEqual(result['nodes'][0]['container'],'clab-lab-a')
        self.assertEqual(result['hosts'][0]['name'],'h1')


class MappingHealthTests(unittest.TestCase):
    def test_lane_mapping(self):
        _,s=fixture(); self.assertEqual(resolve(s['a'].data,dict(port='eth2'))['sonic'],'Ethernet4')

    def test_ambiguity_does_not_guess(self):
        _,s=fixture(); s['a'].data['links'].append(dict(ifname='eth1'))
        self.assertIsNone(resolve(s['a'].data,dict(port='eth1'))['linux'])

    def test_missing_map(self):
        _,s=fixture(); s['a'].data['files']={}
        self.assertIsNone(resolve(s['a'].data,dict(port='eth1'))['linux'])

    def test_vlan_range(self):
        d={'vlans':[dict(ifname='p',vlans=[dict(vlan=100,vlanEnd=200)])]}
        self.assertTrue(vlan_present(d,'p',150));self.assertFalse(vlan_present(d,'p',201))

    def test_valid_precheck(self):
        t,s=fixture(); self.assertTrue(Health().evaluate(t,s).passed)

    def test_lldp_allowed(self):
        t,s=fixture(); s['a'].data['db']['APPL_DB']['keys'].append('LLDP_LOC_CHASSIS')
        self.assertTrue(Health().evaluate(t,s).passed)

    def test_failed_listener_blocks(self):
        t,s=fixture();s['a'].data['supervisors']['local']['stdout']+='\nsupervisor-proc-exit-listener FATAL exited'
        h=Health().evaluate(t,s);self.assertFalse(h.passed)
        self.assertTrue(any(c['check']=='Daemon supervisor-proc-exit-listener' and c['status']=='FAIL' for c in h.checks))

    def test_running_orchagent_blocks(self):
        t,s=fixture();s['a'].data['processes']['stdout']+='\n99 orchagent'
        self.assertFalse(Health().evaluate(t,s).passed)

    def test_missing_runtime_state_blocks(self):
        t,s=fixture();s['a'].data['db']['STATE_DB']['entries'].pop('PORT_TABLE|Ethernet0')
        self.assertFalse(Health().evaluate(t,s).passed)

    def test_one_sided_link_blocks(self):
        t,s=fixture();s['b'].data['links'][1]['flags']=['UP']
        self.assertFalse(Health().evaluate(t,s).passed)

    def test_routed_triangle_blocks_stp(self):
        t,s=fixture();s['a'].data['links'][1].pop('master')
        self.assertFalse(Health().evaluate(t,s).passed)

    def test_db_error_not_empty_success(self):
        t,s=fixture();s['b'].data['db']['CONFIG_DB']['error']='socket refused'
        self.assertFalse(Health().evaluate(t,s).passed)

    def test_multiple_vlans_require_selection(self):
        t,s=fixture()
        for sw in s.values():
            for port in ('Ethernet0','Ethernet4'):
                sw.data['db']['CONFIG_DB']['entries']['VLAN_MEMBER|Vlan200|'+port]={}
        self.assertFalse(Health().evaluate(t,s).passed)
        self.assertTrue(Health().evaluate(t,s,vlan=100).passed)

    def test_stopped_optional_not_failure(self):
        _,s=fixture(); rows=daemon_rows(s['a'].data)
        self.assertEqual(next(x['status'] for x in rows if x['daemon']=='intfsyncd'),'N/A')


class StpTests(unittest.TestCase):
    def test_correct_triangle(self):
        t,s=fixture();r=evaluate(t,s,100);self.assertEqual(r['status'],'PASS',r['errors']);self.assertEqual(r['root']['node'],'a')

    def test_actual_kernel_loop_fails(self):
        t,s=fixture();s['c'].data['vlans'][0]['vlans']=[dict(vlan=100)]
        r=evaluate(t,s,100);self.assertEqual(r['status'],'FAIL');self.assertTrue(r['graph']['cycle'])

    def test_disconnected_graph_fails(self):
        t,s=fixture();s['a'].data['vlans'][0]['vlans']=[]
        self.assertFalse(evaluate(t,s,100)['graph']['connected'])

    def test_root_disagreement(self):
        t,s=fixture();s['b'].data['db']['APPL_DB']['entries']['STP_VLAN_TABLE:Vlan100']['root_bridge_id']='8000000000000002'
        self.assertEqual(evaluate(t,s,100)['status'],'FAIL')

    def test_missing_root_fails(self):
        t,s=fixture();s['c'].data['db']['APPL_DB']['entries'].pop('STP_VLAN_TABLE:Vlan100')
        self.assertEqual(evaluate(t,s,100)['status'],'FAIL')

    def test_missing_daemon_fails(self):
        t,s=fixture();s['a'].data['processes']['stdout']=''
        self.assertEqual(evaluate(t,s,100)['status'],'FAIL')

    def test_vlan_filtering_off_cannot_block_by_membership(self):
        t,s=fixture();s['c'].data['links'][0]['linkinfo']['info_data']['vlan_filtering']=0
        self.assertEqual(evaluate(t,s,100)['status'],'FAIL')

    def test_enum_namespaces_not_confused(self):
        self.assertEqual(kernel_state(3),'forwarding');self.assertEqual(kernel_state(4),'discarding')
        self.assertIsNone(normalized_state(4))

    def test_graph_cycle_and_isolation(self):
        self.assertTrue(graph(['a','b','c'],[['a','b'],['b','c']])['tree'])
        self.assertTrue(graph(['a','b','c'],[['a','b'],['b','c'],['c','a']])['cycle'])
        self.assertFalse(graph(['a','b','c'],[['a','b']])['connected'])

    def test_invalid_bridge_ids(self):
        self.assertIsNone(bridge_id('NA')); self.assertIsNone(bridge_id('0'))
        self.assertEqual(bridge_id('8000.001122334455'),'8000001122334455')


class EvidenceTests(unittest.TestCase):
    def test_timeout(self):
        r=local([sys.executable,'-c','import time;time.sleep(2)'],timeout=.05)
        self.assertTrue(r.timeout);self.assertEqual(r.returncode,124)

    def test_stderr_and_exit_preserved(self):
        r=local([sys.executable,'-c','import sys;print("failure",file=sys.stderr);sys.exit(7)'])
        self.assertEqual(r.returncode,7);self.assertIn('failure',r.stderr)

    def test_fdb_move(self):
        a=[dict(mac='02:00:00:00:00:01',vlan=100,dev='p1')]
        b=[dict(mac='02:00:00:00:00:01',vlan=100,dev='p2')]
        self.assertEqual(len(movement(a,b,{'p1','p2'})),1)
        a[0]['state']='permanent';self.assertEqual(movement(a,b,{'p1','p2'}),[])

    def test_missing_inventory_report(self):
        report=render(dict(timestamp='now',pretest='FAIL',overall='FAIL'))
        self.assertIn('FAIL',report)


if __name__=='__main__':
    unittest.main()

class WorkflowTests(unittest.TestCase):
    def test_health_failure_never_calls_stp_or_ping(self):
        import sonic_test_agent as agent
        t,s=fixture()
        s['a'].data['services']['stdout']='system-health.service failed'
        class FakeSwitch:
            def __init__(self,node):
                self.node=node;self.data=s[node['name']].data;self.mappings={}
                self.runner=SimpleNamespace(records=[])
            def snapshot(self): return self.data
            def tc(self): self.data['filters']={}
            def close(self): pass
        with tempfile.TemporaryDirectory() as tmp:
            args=SimpleNamespace(topology='unused',switches=None,gns3_api=None,mapping=None,vlan=None,
                                 report_dir=tmp+'/report',health_only=False,stp_failover=True,convergence_timeout=5,interval=1)
            with patch.object(agent,'arguments',return_value=args),patch.object(agent,'discover',return_value=t),\
                 patch.object(agent,'Switch',FakeSwitch),patch.object(agent,'converge') as stp,\
                 patch.object(agent,'run_probes') as ping,patch('builtins.print'):
                self.assertEqual(agent.main(),1)
                stp.assert_not_called();ping.assert_not_called()
            data=json.loads(Path(tmp+'/report/evidence.json').read_text())
            self.assertEqual(data['stp']['status'],'NOT RUN')

    def test_failover_restores_on_interrupt(self):
        import failover
        t,s=fixture(); calls=[]
        for sw in s.values():
            def run(argv,**kw):
                calls.append(argv)
                return SimpleNamespace(returncode=0,dict=lambda: {'argv':argv,'returncode':0})
            sw.runner=SimpleNamespace(run=run)
            sw.snapshot=lambda:None
            sw.json_command=lambda argv:[{'flags':[]}] if calls[-1][-1]=='down' else [{'flags':['UP']}]
        baseline=evaluate(t,s,100)
        with tempfile.TemporaryDirectory() as tmp:
            with patch.object(failover,'converge',side_effect=[KeyboardInterrupt(),(baseline,[])]),\
                 patch.object(failover,'run_probes',return_value={'status':'PASS'}):
                with self.assertRaises(KeyboardInterrupt):
                    failover.run(t,s,100,baseline,tmp,5,1)
            self.assertTrue(Path(tmp,'failover-recovery.json').exists())
            self.assertTrue(Path(tmp,'failover-result.json').exists())
        self.assertEqual(calls[-1][-1],'up')

    def test_mst_same_region_adapter(self):
        t,s=fixture()
        for sw in s.values():
            cfg=sw.data['db']['CONFIG_DB']['entries'];cfg['STP|GLOBAL']={'mode':'mst'}
            cfg['STP_MST|GLOBAL']={'name':'lab','revision':'1'}
            cfg['STP_MST_INST|1']={'vlan_list':'100','bridge_priority':'32768'}
            old=sw.data['db']['APPL_DB']['entries'];br=old['STP_VLAN_TABLE:Vlan100']
            new={'STP_MST_INST_TABLE:1':dict(bridge_address=br['bridge_id'],regional_root_address=br['root_bridge_id'],root_port=br['root_port'])}
            for port in ('Ethernet0','Ethernet4'):
                new['STP_MST_PORT_TABLE:1:'+port]=old['STP_VLAN_PORT_TABLE:Vlan100:'+port]
            sw.data['db']['APPL_DB']['entries']=new
        self.assertEqual(evaluate(t,s,100)['status'],'PASS')
        s['a'].data['db']['CONFIG_DB']['entries']['STP_MST|GLOBAL']['revision']='2'
        self.assertEqual(evaluate(t,s,100)['status'],'FAIL')

class AdditionalTests(unittest.TestCase):
    def test_native_kernel_json_names(self):
        t,s=fixture()
        for name,sw in s.items():
            d=sw.data
            d['db']['CONFIG_DB']['entries'].pop('STP|GLOBAL')
            br=d['db']['APPL_DB']['entries']['STP_VLAN_TABLE:Vlan100']
            d['links'][0]['linkinfo']['info_data'].update(stp_state=1,bridge_id=br['bridge_id'],root_id=br['root_bridge_id'],
                                                        root_port={'a':0,'b':1,'c':2}[name])
            for i,port in enumerate(('Ethernet0','Ethernet4')):
                raw=d['db']['APPL_DB']['entries']['STP_VLAN_PORT_TABLE:Vlan100:'+port]
                state=4 if raw['port_state']=='BLOCKING' else 3
                d['links'][i+1]['linkinfo']=dict(info_slave_data=dict(no=hex(i+1),bridge_id=raw['desig_bridge'],state=state,cost=20000))
                d['bridge_links'][i]['state']=state
        r=evaluate(t,s,100)
        self.assertEqual(r['status'],'PASS',r['errors'])

    def test_lldp_wrong_peer_blocks(self):
        t,s=fixture()
        for name,sw in s.items():
            sw.data['db']['APPL_DB']['entries']['LLDP_LOC_CHASSIS']={'lldp_loc_chassis_id':'00:11:22:33:44:'+str(ord(name))}
        s['a'].data['db']['APPL_DB']['entries']['LLDP_ENTRY_TABLE:Ethernet0']={
            'lldp_rem_chassis_id':'00:00:00:00:00:00','lldp_rem_port_id':'Ethernet0'}
        h=Health().evaluate(t,s)
        self.assertFalse(h.passed)
        self.assertTrue(any(c['check']=='LLDP peer eth1' and c['status']=='FAIL' for c in h.checks))

    def test_console_replayed_login_does_not_override_current_shell(self):
        from transport import Console
        import base64
        token='abcd'
        encoded=base64.b64encode(json.dumps(dict(stdout='ok',stderr='',returncode=0,duration=.1,timeout=False)).encode())
        c=object.__new__(Console);sent=[]
        c.line=sent.append
        data=iter([b'old login: ',b'',b'mahmut@sonic:~$ ',b'',b'\r\nNTA_abcd\r\n',
                   b'NTA_RESULT_abcd:'+encoded+b'\r\n'])
        c.receive=lambda:next(data)
        with patch('transport.uuid.uuid4',return_value=SimpleNamespace(hex=token)):
            r=c.run(['printf','hello'],10)
        self.assertEqual(r['stdout'],'ok')
        self.assertTrue(all(len(x)<4096 for x in sent))

    def test_console_current_login_prevents_command_execution(self):
        from transport import Console
        c=object.__new__(Console);sent=[];c.line=sent.append
        data=iter([b'old shell:~$ ',b'',b'sonic login: ',b''])
        c.receive=lambda:next(data)
        with self.assertRaisesRegex(RuntimeError,'logged out'):
            c.run(['hostname'],10)
        self.assertEqual(sent,[''])
