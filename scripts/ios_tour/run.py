"""Runs the tour on the iPhone sizes App Store Connect asks for."""
import json
import os
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
APP = ROOT / 'revocred_flutter/build/ios/iphonesimulator/Runner.app'
OUT = ROOT / 'ios-tour-out'
DEVICES = ('iPhone 17 Pro Max', 'iPhone 17 Pro', 'iPhone SE (3rd generation)')
FLOWS = ('guest', 'member', 'reminders', 'revo', 'report')


def sim(*args, timeout=300):
    return subprocess.run(['xcrun', 'simctl', *args], capture_output=True, text=True, timeout=timeout)


def main():
    OUT.mkdir(exist_ok=True)
    listed = json.loads(sim('list', 'devices', 'available', '--json').stdout)['devices']
    newest = {}
    for runtime in sorted(listed):
        for device in listed[runtime]:
            newest[device['name']] = device['udid']
    failed = []
    with (OUT / 'server.log').open('w') as log:
        server = subprocess.Popen([sys.executable, str(HERE / 'serve.py')], stderr=log)
        try:
            for name in os.environ.get('TOUR_DEVICES', ','.join(DEVICES)).split(','):
                udid = newest.get(name)
                if not udid:
                    failed.append(f'{name}: not on this runner')
                    continue
                place = OUT / name.replace(' ', '-').replace('(', '').replace(')', '')
                (place / 'shots').mkdir(parents=True, exist_ok=True)
                sim('boot', udid)
                print(sim('bootstatus', udid, '-b', timeout=600).stdout[-200:], flush=True)
                sim('status_bar', udid, 'override', '--time', '9:41', '--batteryState', 'charged',
                    '--batteryLevel', '100', '--wifiBars', '3', '--cellularBars', '4')
                print(name, sim('install', udid, str(APP)).stderr, flush=True)
                for flow in FLOWS:
                    # The first start on a cold simulator can miss a tap.
                    for attempt in (1, 2):
                        with (place / f'{flow}.log').open('w') as output:
                            done = subprocess.run(
                                ['maestro', '--device', udid, 'test', '--no-ansi',
                                 '--debug-output', str(place / f'{flow}-debug-{attempt}'),
                                 str(HERE / f'{flow}.yaml')],
                                cwd=place, stdout=output, stderr=subprocess.STDOUT, timeout=1200)
                        if not done.returncode:
                            break
                        sim('io', udid, 'screenshot', str(place / f'{flow}-stopped-{attempt}.png'))
                    print((place / f'{flow}.log').read_text()[-2500:], flush=True)
                    if done.returncode:
                        failed.append(f'{name}: {flow}')
                sim('shutdown', udid)
        finally:
            server.terminate()
    print('FAILED ' + '; '.join(failed) if failed else 'Tour finished.')
    return 1 if failed else 0


if __name__ == '__main__':
    raise SystemExit(main())
