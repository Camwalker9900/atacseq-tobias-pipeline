#!/usr/bin/env python3
"""
Parse YAML config and output shell-compatible variable exports.
Usage: eval $(python scripts/parse_config.py config/config.yaml)
"""

import sys
import yaml
import os

def flatten_dict(d, parent_key='', sep='_'):
    """Flatten nested dict into KEY=value pairs."""
    items = []
    for k, v in d.items():
        new_key = f"{parent_key}{sep}{k}".upper() if parent_key else k.upper()
        if isinstance(v, dict):
            items.extend(flatten_dict(v, new_key, sep=sep).items())
        elif isinstance(v, list):
            items.append((new_key, ','.join(str(x) for x in v)))
        elif isinstance(v, bool):
            items.append((new_key, 'true' if v else 'false'))
        else:
            items.append((new_key, str(v)))
    return dict(items)

def main():
    if len(sys.argv) < 2:
        print("Usage: python parse_config.py <config.yaml>", file=sys.stderr)
        sys.exit(1)

    config_path = sys.argv[1]
    if not os.path.exists(config_path):
        print(f"Error: config file not found: {config_path}", file=sys.stderr)
        sys.exit(1)

    with open(config_path) as f:
        config = yaml.safe_load(f)

    flat = flatten_dict(config)
    for k, v in flat.items():
        # Sanitize key for shell variable name
        key = k.replace('-', '_').replace('.', '_')
        # Use single quotes to prevent shell expansion; escape embedded single quotes
        safe_v = str(v).replace("'", "'\"'\"'")
        print(f"export CFG_{key}='{safe_v}'")

if __name__ == '__main__':
    main()
