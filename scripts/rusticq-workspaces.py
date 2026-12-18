#!/usr/bin/env python3
"""RusticQ workspace slots for ordinary Hyprland conf configurations."""
import argparse
import json
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mode', choices=['focus', 'move', 'silent'])
    parser.add_argument('slot', type=int, choices=range(1, 11))
    args = parser.parse_args()
    result = subprocess.run(['hyprctl', '-j', 'monitors'], capture_output=True, text=True, timeout=4, check=True)
    monitor = next(item for item in json.loads(result.stdout) if item.get('focused'))
    workspace = int(monitor['id']) * 10 + args.slot
    action = {'focus': 'workspace', 'move': 'movetoworkspace', 'silent': 'movetoworkspacesilent'}[args.mode]
    subprocess.run(['hyprctl', 'dispatch', action, str(workspace)], check=True, timeout=4)


if __name__ == '__main__':
    main()
