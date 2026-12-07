"""The admin, the sample database and the users of a project's Metabase, through the app's own API, from this machine
(Python's standard library only). The Metabase builder of the Webship Workspace copies this file into the project
(.webship-metabase/) and runs

    python3 -I metabase-admin.py <the app's address> <command> [<argument>]     with its input from the builder, never a
                                                                                command line:

  admin    input: the admin's password. The app's first start leaves its setup open to whoever comes first: the admin
           (admin@example.com) is made through its setup API with its one-time setup token, and anonymous tracking set
           off. When the setup is done already and the admin signs in with the password, it is kept. Says "admin made"
           or "admin kept".
  sample   argument: where the app reads the sample SQLite file in its container. Input: the admin's password.
           Connects the sample database "Allotment Society" when it is not there, and waits for its three tables. Says
           "sample connected" or "sample kept".
  viewer   input: the admin's password, the user's e-mail, its password. Makes the user (not an admin), or makes it
           active again and sets its password when it is there. Says "made <e-mail>".
  remove   input: the admin's password, the user's e-mail. Deactivates the user (never the admin; the app keeps a user's
           history and has no removal). Says "removed <e-mail>".

The project's address may be DDEV's https with its own certificate: the request does not ask a public authority for it.
It never prints a password or a session.
"""
import json
import ssl
import sys
import time
import urllib.error
import urllib.request

BASE = sys.argv[1].rstrip('/')
COMMAND = sys.argv[2] if len(sys.argv) > 2 else ''
ARGUMENT = sys.argv[3] if len(sys.argv) > 3 else ''
ADMIN = 'admin@example.com'
SAMPLE = 'Allotment Society'
CONTEXT = ssl.create_default_context()
CONTEXT.check_hostname = False
CONTEXT.verify_mode = ssl.CERT_NONE


def call(method, path, data=None, session=None):
    req = urllib.request.Request(BASE + path, method=method, data=json.dumps(data).encode() if data is not None else None)
    req.add_header('Content-Type', 'application/json')
    req.add_header('User-Agent', 'webship-workspace')
    if session:
        req.add_header('X-Metabase-Session', session)
    try:
        with urllib.request.urlopen(req, timeout=120, context=CONTEXT) as res:
            body = res.read().decode() or '{}'
            return res.status, (json.loads(body) if body.strip().startswith(('{', '[')) else {})
    except urllib.error.HTTPError as e:
        # What the app says is wrong (a field and its rule), never what was sent.
        try:
            body = json.loads(e.read().decode() or '{}')
        except ValueError:
            body = {}
        return e.code, {'errors': body.get('errors')} if isinstance(body, dict) and isinstance(body.get('errors'), dict) else {}


def why(body):
    errors = body.get('errors') if isinstance(body, dict) else None
    if not errors:
        return ''
    flat = []
    for key, value in errors.items():
        if isinstance(value, dict):
            flat += [f'{key}.{k}: {v}' for k, v in value.items() if isinstance(v, str)]
        elif isinstance(value, str):
            flat.append(f'{key}: {value}')
    return (': ' + '; '.join(flat))[:300] if flat else ''


def sign_in(email, password):
    status, body = call('POST', '/api/session', {'username': email, 'password': password})
    return body.get('id') if status == 200 and isinstance(body, dict) else None


def sign_out(session):
    if session:
        call('DELETE', '/api/session', session=session)


def line():
    # The next line that is not empty (a password file may end with a newline of its own).
    for raw in sys.stdin:
        if raw.strip():
            return raw.strip()
    return ''


def items(body):
    return body.get('data', []) if isinstance(body, dict) else (body or [])


def admin():
    password = line()
    if len(password) < 12:
        raise SystemExit('The admin password must be 12 characters or more.')
    status, props = call('GET', '/api/session/properties')
    if status != 200:
        raise SystemExit(f'The app does not answer its setup properties (it answered {status}).')
    token = props.get('setup-token')
    if token and not props.get('has-user-setup'):
        status, body = call('POST', '/api/setup', {
            'token': token,
            'user': {'first_name': 'Site', 'last_name': 'Admin', 'email': ADMIN, 'password': password, 'site_name': SAMPLE},
            'prefs': {'site_name': SAMPLE, 'site_locale': 'en', 'allow_tracking': False},
        })
        if status != 200:
            raise SystemExit(f'The admin could not be made through the setup API (the app answered {status}{why(body)}).')
        said = 'admin made'
    else:
        said = 'admin kept'
    session = sign_in(ADMIN, password)
    if not session:
        raise SystemExit('The admin does not sign in with the password in its file.')
    call('PUT', '/api/setting/anon-tracking-enabled', {'value': False}, session)
    sign_out(session)
    print(said)


def sample():
    if not ARGUMENT.endswith('.sqlite'):
        raise SystemExit('Where the app reads the sample SQLite file, please.')
    session = sign_in(ADMIN, line())
    if not session:
        raise SystemExit('The admin could not sign in with the password in its file.')
    try:
        status, dbs = call('GET', '/api/database', session=session)
        db = next((d for d in items(dbs) if d.get('name') == SAMPLE), None)
        said = 'sample kept'
        if not db:
            status, db = call('POST', '/api/database', {
                'engine': 'sqlite', 'name': SAMPLE, 'details': {'db': ARGUMENT}, 'is_full_sync': True,
            }, session)
            if status != 200:
                raise SystemExit(f'The sample database could not be connected (the app answered {status}).')
            said = 'sample connected'
        for _ in range(60):
            status, meta = call('GET', f'/api/database/{db["id"]}/metadata', session=session)
            if len((meta or {}).get('tables') or []) >= 3:
                break
            time.sleep(2)
        else:
            raise SystemExit('The sample database is connected, but its tables did not show within two minutes.')
        print(said)
    finally:
        sign_out(session)


def user():
    admin_password = line()
    email = line()
    if not email or '@' not in email or email.lower() == ADMIN:
        raise SystemExit('A user\'s e-mail, please (never the admin\'s).')
    session = sign_in(ADMIN, admin_password)
    if not session:
        raise SystemExit('The admin could not sign in with the password in its file.')
    try:
        status, body = call('GET', '/api/user?status=all&query=' + urllib.request.quote(email), session=session)
        found = [u for u in items(body) if str(u.get('email', '')).lower() == email.lower() and not u.get('is_superuser')]
        if COMMAND == 'viewer':
            password = line()
            if len(password) < 12:
                raise SystemExit('The user\'s password must be 12 characters or more.')
            if found:
                uid = found[0]['id']
                if not found[0].get('is_active'):
                    call('PUT', f'/api/user/{uid}/reactivate', session=session)
            else:
                local = email.split('@')[0].replace('.', ' ').replace('-', ' ').title().split()
                status, made = call('POST', '/api/user', {
                    'first_name': local[0] if local else 'Webship', 'last_name': ' '.join(local[1:]) or 'User', 'email': email,
                }, session)
                if status != 200:
                    raise SystemExit(f'The user {email} could not be made (the app answered {status}).')
                uid = made['id']
            status, body = call('PUT', f'/api/user/{uid}/password', {'password': password}, session)
            if status not in (200, 204):
                raise SystemExit(f'The password of {email} could not be set (the app answered {status}{why(body)}).')
            print(f'made {email}')
        elif COMMAND == 'remove':
            for u in found:
                if u.get('is_active'):
                    call('DELETE', f'/api/user/{u["id"]}', session=session)
            print(f'removed {email}')
    finally:
        sign_out(session)


def main():
    if COMMAND == 'admin':
        admin()
    elif COMMAND == 'sample':
        sample()
    elif COMMAND in ('viewer', 'remove'):
        user()
    else:
        raise SystemExit('A command, please: admin, sample, viewer or remove.')


if __name__ == '__main__':
    main()
