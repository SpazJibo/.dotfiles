#!/usr/bin/env python3
"""User-owned DADE compatibility guard; never downloads or upgrades implicitly."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import pty
import re
import select
import shutil
import signal
import struct
import subprocess
import sys
import tempfile
import termios
import time

BASE = Path(__file__).resolve().parent
HOME = Path.home() / '.hermes'
SOURCE = BASE / 'dade.yaml'
BACKUPS = HOME / 'theme-backups'


def runtime():
    command = shutil.which('hermes')
    if not command:
        raise RuntimeError('hermes is not on PATH')
    launcher = Path(command).resolve()
    first = launcher.read_text().splitlines()[0]
    if not first.startswith('#!') or not Path(first[2:]).is_file():
        raise RuntimeError('Unknown Hermes launcher; inspect before adapting the guard')
    python = first[2:]
    probe = subprocess.check_output([python, '-c',
        'import pathlib,hermes_cli; print(pathlib.Path(hermes_cli.__file__).parent)'], text=True).strip()
    entry = Path(probe) / 'tui_dist/entry.js'
    if not entry.is_file():
        raise RuntimeError('No JS TUI bundle found; new layout needs compatibility review')
    return command, python, entry


def backup(path):
    BACKUPS.mkdir(parents=True, exist_ok=True, mode=0o700)
    digest = hashlib.sha256(path.read_bytes()).hexdigest()[:12]
    target = BACKUPS / (path.name + '.' + digest)
    if not target.exists():
        shutil.copy2(path, target)
        target.chmod(0o600)
    return target


def transform(text):
    start = text.index('function fromSkin(')
    end = text.index('\nvar ', start)
    body = text[start:end]
    mappings = {
        'statusBg': ('status_bar_bg', 'd.color.statusBg'),
        'statusFg': ('status_bar_text', 'd.color.statusFg'),
        'statusGood': ('status_bar_good', 'c("ui_ok") ?? d.color.statusGood'),
        'statusWarn': ('status_bar_warn', 'c("ui_warn") ?? d.color.statusWarn'),
        'statusBad': ('status_bar_bad', 'd.color.statusBad'),
        'statusCritical': ('status_bar_critical', 'd.color.statusCritical'),
        'diffAdded': ('diff_added', 'd.color.diffAdded'),
        'diffRemoved': ('diff_removed', 'd.color.diffRemoved'),
        'diffAddedWord': ('diff_added_word', 'd.color.diffAddedWord'),
        'diffRemovedWord': ('diff_removed_word', 'd.color.diffRemovedWord'),
    }
    changes = 0
    for prop, (key, original) in mappings.items():
        old = f'{prop}: {original},'
        new = f'{prop}: c("{key}") ?? {original},'
        # Accept the exact managed patch, otherwise require the exact known baseline.
        if new in body:
            continue
        if body.count(old) != 1:
            raise RuntimeError(f'Upstream changed {prop}; no files written. Review fromSkin first.')
        body = body.replace(old, new, 1)
        changes += 1
    old, new = 'icon: d.brand.icon,', 'icon: branding.icon ?? d.brand.icon,'
    if new not in body:
        if body.count(old) != 1:
            raise RuntimeError('Upstream branding changed; no files written')
        body = body.replace(old, new, 1)
        changes += 1
    return text[:start] + body + text[end:], changes


def verify_mapping(text, python):
    start = text.index('function fromSkin(')
    end = text.index('\nvar ', start)
    skin = json.loads(subprocess.check_output([python, '-c',
        'import yaml,json,sys;print(json.dumps(yaml.safe_load(open(sys.argv[1]))))', str(SOURCE)], text=True))
    # Execute the actual installed mapping, not a reimplementation of it.
    harness = '''const fs=require('fs'),vm=require('vm'),assert=require('assert');
const x=JSON.parse(fs.readFileSync(0,'utf8'));
const defaults={color:{},brand:{}};
const context={DEFAULT_THEME:defaults,DEFAULT_LIGHT_MODE:false,process:{env:{}},
normalizeThemeForAnsiLightTerminal:t=>t,cleanPromptSymbol:(s,f)=>s||f,mix:()=>''};
vm.createContext(context); vm.runInContext(x.fn,context);
const t=context.fromSkin(x.skin.colors,x.skin.branding,x.skin.banner_logo);
for(const [prop,key] of Object.entries(x.map))assert.strictEqual(t.color[prop],x.skin.colors[key],prop);
assert.strictEqual(t.brand.name,'DADE');assert.strictEqual(t.brand.icon,'✦');
assert.ok(t.bannerLogo.includes('██████╗  █████╗ ██████╗ ███████╗'));
console.log('PASS: installed JS mapping, DADE branding/logo, violet/crimson status and diff colors');'''
    mapping = {'primary': 'ui_primary', 'warn': 'ui_warn', 'statusBg': 'status_bar_bg',
               'statusFg': 'status_bar_text', 'statusGood': 'status_bar_good',
               'statusWarn': 'status_bar_warn', 'statusBad': 'status_bar_bad',
               'statusCritical': 'status_bar_critical', 'diffAdded': 'diff_added',
               'diffRemoved': 'diff_removed', 'diffAddedWord': 'diff_added_word',
               'diffRemovedWord': 'diff_removed_word'}
    subprocess.run(['node', '-e', harness], input=json.dumps(
        {'fn': text[start:end], 'skin': skin, 'map': mapping}), text=True, check=True)


def atomic_write(path, data):
    fd, tmp = tempfile.mkstemp(prefix='.' + path.name, dir=path.parent)
    try:
        with os.fdopen(fd, 'wb') as f:
            f.write(data)
        os.chmod(tmp, path.stat().st_mode & 0o777 if path.exists() else 0o600)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def apply(command, python, entry):
    original = entry.read_text()
    updated, changes = transform(original)
    verify_mapping(updated, python)
    # Syntax-check the candidate BEFORE replacing any installed code.
    with tempfile.TemporaryDirectory(prefix='dade-syntax-') as d:
        candidate = Path(d) / 'entry.js'
        candidate.write_text(updated)
        subprocess.run(['node', '--check', str(candidate)], check=True)
    if changes:
        saved = backup(entry)
        atomic_write(entry, updated.encode())
        print(f'Applied {changes} guarded mappings. Bundle rollback: {saved}')
    target = HOME / 'skins/dade.yaml'
    target.parent.mkdir(parents=True, exist_ok=True)
    if not target.exists() or target.read_bytes() != SOURCE.read_bytes():
        if target.exists():
            print(f'Skin backup: {backup(target)}')
        atomic_write(target, SOURCE.read_bytes())
    cfg = HOME / 'config.yaml'
    if cfg.exists():
        backup(cfg)  # private: config may contain sensitive configuration
    env = dict(os.environ, HERMES_HOME=str(HOME), HERMES_PROFILE='default')
    subprocess.run([command, 'config', 'set', 'display.skin', 'dade'], env=env, check=True)
    print(f'DADE active in {HOME}; no running session restarted.')


def check(python, entry):
    text = entry.read_text()
    _, changes = transform(text)
    if changes:
        raise RuntimeError(f'{changes} theme mappings missing; run dade-theme apply')
    if (HOME / 'skins/dade.yaml').read_bytes() != SOURCE.read_bytes():
        raise RuntimeError('Live skin differs from dotfiles; review before applying')
    env = dict(os.environ, HERMES_HOME=str(HOME), HERMES_PROFILE='default')
    probe = '''from tui_gateway.server import resolve_skin
s=resolve_skin()
assert s['name']=='dade',s.get('name')
assert s['colors']['ui_warn']=='#DC143C'
assert s['branding']['icon']=='✦'
assert s['banner_logo']
print('PASS: real Python gateway resolves DADE, custom icon, logo and crimson warnings')'''
    subprocess.run([python, '-c', probe], env=env, check=True)
    verify_mapping(text, python)


def smoke(python, entry):
    with tempfile.TemporaryDirectory(prefix='dade-tui-') as d:
        home = Path(d)
        (home / 'skins').mkdir()
        shutil.copy2(SOURCE, home / 'skins/dade.yaml')
        (home / 'config.yaml').write_text('display:\n  skin: dade\n  tui_auto_resume_recent: false\n')
        env = dict(os.environ, HERMES_HOME=d, HERMES_PROFILE='default', TERM='xterm-256color', COLORTERM='truecolor')
        env['PATH'] = str(Path(python).parent) + os.pathsep + env['PATH']
        for k in list(env):
            if k.startswith('HERMES_TUI_'):
                env.pop(k)
        for cols in [100, 120]:
            master, slave = pty.openpty()
            fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack('HHHH', 45, cols, 0, 0))
            p = subprocess.Popen(['node', str(entry)], stdin=slave, stdout=slave, stderr=slave,
                                 cwd=home, env=env, start_new_session=True)
            os.close(slave)
            raw = b''
            try:
                until = time.monotonic() + 15
                while time.monotonic() < until and p.poll() is None:
                    if select.select([master], [], [], .2)[0]:
                        try:
                            raw += os.read(master, 131072)
                        except OSError:
                            break
                text = re.sub(r'\x1b\[[0-?]*[ -/]*[@-~]', '', raw.decode(errors='replace'))
                assert '██████╗  █████╗ ██████╗ ███████╗' in text, f'No DADE logo at {cols} cols'
                assert b'168;85;247' in raw or b'205;140;255' in raw, 'Missing violet ANSI'
                assert '✦' in text, 'Missing custom brand icon'
                assert '██╗  ██╗███████╗██████╗' not in text, 'Stock Hermes logo returned'
                print(f'PASS: real isolated TUI, {cols} columns, {len(raw)} bytes; DADE logo/icon/violet, no stock logo')
            finally:
                if p.poll() is None:
                    os.killpg(p.pid, signal.SIGTERM)
                    try:
                        p.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        os.killpg(p.pid, signal.SIGKILL)
                        p.wait()
                os.close(master)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['apply', 'check', 'smoke', 'launch', 'upgrade'])
    parser.add_argument('args', nargs=argparse.REMAINDER)
    opts = parser.parse_args()
    if os.environ.get('HERMES_HOME') not in (None, '', str(HOME)) or os.environ.get('HERMES_PROFILE') not in (None, '', 'default'):
        raise RuntimeError('Guard is scoped to default DADE only; refusing another profile')
    args = opts.args[1:] if opts.args[:1] == ['--'] else opts.args
    if opts.action == 'upgrade':
        if not args:
            raise RuntimeError('Provide the actual installer/update command after --; no implicit pip upgrade')
        command, python, entry = runtime()
        apply(command, python, entry)
        check(python, entry)
        smoke(python, entry)
        print('Theme preflight passed; running explicit upgrade command.', flush=True)
        subprocess.run(args, check=True)
    command, python, entry = runtime()  # rediscover after upgrades
    if opts.action in ['apply', 'launch', 'upgrade']:
        apply(command, python, entry)
    if opts.action in ['check', 'launch', 'upgrade']:
        check(python, entry)
    if opts.action in ['smoke', 'upgrade']:
        smoke(python, entry)
    if opts.action == 'launch':
        if any(a in ['-p', '--profile'] or a.startswith('--profile=') for a in args):
            raise RuntimeError('dade-hermes is default-profile only; use hermes for the crew')
        os.execvp(command, [command, '--tui'] + args)


if __name__ == '__main__':
    try:
        main()
    except (RuntimeError, ValueError, AssertionError, subprocess.CalledProcessError, OSError) as e:
        print(f'DADE theme guard FAILED: {e}', file=sys.stderr)
        sys.exit(1)
