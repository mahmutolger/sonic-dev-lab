"""DB schema helpers; tolerate configured separators, never infer empty=healthy."""


def table(data, db, name):
    d = data.get('db', {}).get(db, {})
    sep = d.get('separator', '|' if db in ('CONFIG_DB', 'STATE_DB') else ':')
    return {k[len(name)+1:]: v for k, v in d.get('entries', {}).items()
            if k.startswith(name+sep)}


def app_classification(keys):
    return {
        'stp_telemetry': [k for k in keys if k.startswith('STP')],
        'lldp_metadata': [k for k in keys if k.startswith('LLDP')],
        'forwarding': [k for k in keys if k.startswith((
            'PORT_TABLE:', 'VLAN_TABLE:', 'VLAN_MEMBER_TABLE:', 'INTF_TABLE:',
            'NEIGH_TABLE:', 'ROUTE_TABLE:', 'ACL_TABLE_TABLE:', 'ACL_RULE_TABLE:'))],
        'other': [k for k in keys if not k.startswith(('STP', 'LLDP', 'PORT_TABLE:',
            'VLAN_TABLE:', 'VLAN_MEMBER_TABLE:', 'INTF_TABLE:', 'NEIGH_TABLE:',
            'ROUTE_TABLE:', 'ACL_TABLE_TABLE:', 'ACL_RULE_TABLE:'))]
    }
