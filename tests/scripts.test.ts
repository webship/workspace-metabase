import test from 'node:test';
import assert from 'node:assert';
import fs from 'fs';
import os from 'os';
import path from 'path';
import http from 'http';
import { spawnSync } from 'child_process';

// Compiled, these tests run from dist/tests, so the package root is one folder further up.
const PKG = fs.existsSync(path.join(__dirname, '..', 'package.json')) ? path.join(__dirname, '..') : path.join(__dirname, '..', '..');
const FUNCTIONS = path.join(PKG, 'scripts', 'functions', 'fun-metabase.sh');
const STAND_INS = path.join(PKG, 'tests', 'fixtures', 'stand-ins.sh');
const read = (f: string) => fs.readFileSync(path.join(PKG, f), 'utf8');
const tmp = (name: string) => fs.mkdtempSync(path.join(os.tmpdir(), `metabase-${name}-`));
const IMAGE = 'docker.io/metabase/metabase@sha256:6ae46d8f7719fd38098cdd79183ded16efe364a74b877dbccad4557396cb32a4';

// The cucumber.js webship-js 2.0.19 scaffolds (bin/init-webship.js), as far as the testing hook reads it.
const SCAFFOLD = `module.exports = {
  default: {
    timeout: 30000,
    requireModule: ['tsx/cjs'],
    require: [
      'node_modules/webship-js/tests/step-definitions/**/*.js',          // Webship-js core step definitions.
      'tests/step-definitions/**/*.js',                                  // Your custom step definitions.
    ],
    paths: ['tests/features/**/*.feature'],
    worldParameters: {
      launchUrl: process.env.LAUNCH_URL || 'http://localhost:8080',
      selectors: {
        css: {},
      },
    },
  },
};
`;

// The plugin's script against the app's API, stood in for: its command and input written to the log, and its answer.
const ADMIN = `metabase_admin_call() { local in ; in="$(cat)" ; printf '%s' "\${in}" > "$LOG.input" ; echo "admin_call $2" >> "$LOG" ; [ "\${FAIL:-}" = admin ] && return 1 ; case "$2" in admin) echo 'admin made' ;; sample) echo "sample connected" ; echo "sample_path $3" >> "$LOG" ;; viewer) echo "made $(sed -n 2p <<< "\${in}" | tr -d '\\r')" ;; remove) echo "removed $(sed -n 2p <<< "\${in}" | tr -d '\\r')" ;; esac ; } ;`;

/** Run bash with the stand-ins and the plugin's functions sourced; every call of a stand-in is written to LOG. */
function bash(script: string, env: Record<string, string> = {}) {
  const dir = tmp('run');
  const log = path.join(dir, 'calls.log');
  const r = spawnSync('bash', ['-c', `source ${STAND_INS}\nsource ${FUNCTIONS}\n${ADMIN}\n${script}`], { encoding: 'utf8', cwd: env.CWD || dir, env: { ...process.env, LOG: log, ...env } });
  const calls = fs.existsSync(log) ? fs.readFileSync(log, 'utf8') : '';
  return { status: r.status, stdout: r.stdout, stderr: r.stderr, calls, dir };
}

/** A workspace with the tooling folder the installer would have filled, and a project folder. */
function workspace(kind: 'metabase' | 'drupal') {
  const root = tmp('ws');
  const dir = path.join(root, 'dev', 'mb1');
  fs.mkdirSync(path.join(dir, '.ddev'), { recursive: true });
  fs.writeFileSync(path.join(dir, '.ddev', 'config.yaml'), `name: mb1\ntype: ${kind === 'drupal' ? 'drupal11' : 'php'}\n`);
  if (kind !== 'drupal') fs.writeFileSync(path.join(dir, '.ddev', 'config.metabase.yaml'), '# Metabase in this project.\n');
  fs.writeFileSync(path.join(dir, 'cucumber.js'), SCAFFOLD);
  fs.writeFileSync(path.join(dir, 'package.json'), JSON.stringify({ name: 'mb1', devDependencies: { 'webship-js': '^2.0.20' } }, null, 2));
  const scripts = path.join(root, 'core', 'scripts');
  const plug = path.join(scripts, 'plugins', 'metabase');
  fs.mkdirSync(plug, { recursive: true });
  for (const f of ['testing/site.feature', 'scripts/metabase-admin.py', 'scripts/allotment.sql']) fs.copyFileSync(path.join(PKG, f), path.join(plug, path.basename(f)));
  return { root, dir, scripts };
}

function loadConfig(file: string, env: Record<string, string> = {}) {
  const r = spawnSync(process.execPath, ['-e', 'process.stdout.write(JSON.stringify(require(process.argv[1])))', file], { encoding: 'utf8', env: { ...process.env, ...env } });
  assert.strictEqual(r.status, 0, r.stderr);
  return JSON.parse(r.stdout);
}

// The app answers at once: no container is asked.
const HEALTHY = `metabase_healthy() { echo "healthy $1" >> "$LOG" ; return 0 ; } ;`;

test('no default users; the user tools make and remove the viewer through the app\'s API, the passwords on the input only', () => {
  const { root, dir } = workspace('metabase');
  const own = path.join(dir, '.webship-metabase');
  fs.mkdirSync(own);
  fs.writeFileSync(path.join(own, 'admin-password'), 'Ws-the-admins-password-of-the-test', { mode: 0o600 });
  const r = bash('set_metabase_users ; echo "users=${#users[@]}" ; add_metabase_users ; ls -l .webship-metabase/webship-viewer-password | cut -c1-10 ; cp "$LOG.input" input.txt ; cp .webship-metabase/webship-viewer-password pw.txt ; cancel_metabase_users', { WORKSPACE_ROOT: root, doc_name: 'dev', PROJECT_NAME: 'mb1', CWD: dir });
  assert.strictEqual(r.status, 0, r.stderr + r.stdout);
  assert.match(r.stdout, /^users=0$/m);
  assert.match(r.stdout, /^-rw-------$/m, 'the password file is 0600');
  assert.match(r.calls, /^admin_call viewer$/m);
  const input = fs.readFileSync(path.join(dir, 'input.txt'), 'utf8');
  const password = fs.readFileSync(path.join(dir, 'pw.txt'), 'utf8').trim();
  assert.ok(input.includes(password) && input.includes('Ws-the-admins-password-of-the-test'), 'the passwords go on the input');
  assert.ok(!r.calls.includes(password), 'and never on a command line');
  assert.match(input, /\nwebship-viewer@example\.com\n/);
  assert.match(r.stdout, /The user webship-viewer@example\.com is deactivated/);
  assert.ok(!fs.existsSync(path.join(own, 'webship-viewer-password')), 'its file removed with it');
});

test('the testing hook adds the step pack, the admin and the file of its password (read at the run), the address and a first feature, once', () => {
  const { dir, scripts } = workspace('metabase');
  const r = bash(`testing_configure_metabase ${dir}`, { WORKSPACE_SCRIPTS: scripts, PROJECT_NAME: 'mb1' });
  assert.strictEqual(r.status, 0, r.stderr + r.stdout);
  assert.strictEqual(JSON.parse(fs.readFileSync(path.join(dir, 'package.json'), 'utf8')).devDependencies['@webship-js/metabase-steps'], '^2.0.0');
  const config = loadConfig(path.join(dir, 'cucumber.js'), { METABASE_PASSWORD_FILE: '' }).default;
  assert.ok(config.require.includes('node_modules/@webship-js/metabase-steps/tests/step-definitions/*.js'));
  assert.strictEqual(config.worldParameters.businessIntelligence.email, 'admin@example.com');
  assert.strictEqual(config.worldParameters.businessIntelligence.passwordFile, path.join(dir, '.webship-metabase', 'admin-password'), 'the project\'s own file, never the password');
  assert.strictEqual(config.worldParameters.launchUrl, 'https://mb1.ddev.site');
  assert.ok(fs.existsSync(path.join(dir, 'tests', 'features', 'site.feature')));
  const again = bash(`testing_configure_metabase ${dir}`, { WORKSPACE_SCRIPTS: scripts, PROJECT_NAME: 'mb1' });
  assert.doesNotMatch(again.stdout, /cucumber\.js:|package\.json:|site\.feature/, 'a second run adds nothing');
});

test('the testing hook leaves any other project alone', () => {
  const { dir, scripts } = workspace('drupal');
  const r = bash(`testing_configure_metabase ${dir}`, { WORKSPACE_SCRIPTS: scripts });
  assert.strictEqual(r.status, 0);
  assert.strictEqual(r.stdout, '');
});

test('a new project on DDEV: Metabase as a service of the project, DDEV\'s PostgreSQL, nginx sending the address, its settings, its admin made and the sample connected', () => {
  const { root, scripts } = workspace('drupal');
  const r = bash(`${HEALTHY} metabase_build`, { WORKSPACE_SCRIPTS: scripts, WORKSPACE_ROOT: root, doc_name: 'dev', PROJECT_NAME: 'mb2', INSTALL: 'yes' });
  assert.strictEqual(r.status, 0, r.stdout + r.stderr);
  const dir = path.join(root, 'dev', 'mb2');
  const own = path.join(dir, '.webship-metabase');
  assert.strictEqual(fs.statSync(own).mode & 0o777, 0o700);
  for (const f of ['admin-password', 'metabase.env', 'encryption-key', 'session-key']) assert.strictEqual(fs.statSync(path.join(own, f)).mode & 0o777, 0o600, f);
  const password = fs.readFileSync(path.join(own, 'admin-password'), 'utf8');
  const secret = fs.readFileSync(path.join(own, 'encryption-key'), 'utf8');
  assert.ok(password.length >= 20 && secret.length >= 64);
  assert.match(password, /\d/, 'the app\'s password rules ask for a digit');
  assert.ok(!r.calls.includes(password) && !r.stdout.includes(password) && !r.calls.includes(secret), 'no secret on a command line or in the output');
  assert.strictEqual(fs.readFileSync(`${r.dir}/calls.log.input`, 'utf8'), password, 'the admin\'s password is the script\'s input');
  const env = fs.readFileSync(path.join(own, 'metabase.env'), 'utf8').split('\n');
  for (const line of ['MB_DB_TYPE=postgres', 'MB_DB_HOST=db', 'MB_DB_DBNAME=db', 'MB_JETTY_PORT=3000', 'MB_SITE_URL=https://mb2.ddev.site', `MB_ENCRYPTION_SECRET_KEY=${secret}`, `MB_SESSION_SECRET_KEY=${fs.readFileSync(path.join(own, 'session-key'), 'utf8')}`,
    'JAVA_OPTS=-Xmx768m -XX:MaxMetaspaceSize=512m -XX:ReservedCodeCacheSize=128m -XX:MaxDirectMemorySize=64m -Xss512k -XX:+UseSerialGC',
    'MB_ANON_TRACKING_ENABLED=false', 'MB_CHECK_FOR_UPDATES=false', 'MB_SNOWPLOW_AVAILABLE=false', 'MB_ENABLE_EMBEDDING=false', 'MB_LOAD_SAMPLE_CONTENT=false']) assert.ok(env.includes(line), line);
  // The sample: a SQLite file of the made-up data, readable by the app, in a folder of its own (never the secrets').
  const sample = path.join(own, 'sample', 'allotment.sqlite');
  assert.strictEqual(fs.readFileSync(sample).subarray(0, 15).toString(), 'SQLite format 3');
  assert.strictEqual(fs.statSync(sample).mode & 0o777, 0o644);
  assert.strictEqual(fs.statSync(path.join(own, 'sample')).mode & 0o777, 0o755);
  const count = spawnSync('python3', ['-I', '-c', 'import sqlite3, sys; c = sqlite3.connect(sys.argv[1]); print(c.execute("select count(*) from harvests").fetchone()[0])', sample], { encoding: 'utf8' });
  assert.strictEqual(count.stdout.trim(), '10');
  assert.match(r.calls, /^sample_path \/webship-sample\/allotment\.sqlite$/m, 'the app reads it where the sample folder is mounted');
  const compose = fs.readFileSync(path.join(dir, '.ddev', 'docker-compose.metabase.yaml'), 'utf8');
  assert.ok(compose.includes(`image: ${IMAGE}`));
  assert.match(compose, /env_file:\n {6}- \.\.\/\.webship-metabase\/metabase\.env/);
  assert.match(compose, /- \.\.\/\.webship-metabase\/sample:\/webship-sample:ro/, 'the sample folder alone, read-only');
  assert.doesNotMatch(compose, /- \.\.\/\.webship-metabase:/, 'never the folder of the secrets');
  assert.match(compose, /depends_on:\n {6}db:\n {8}condition: service_healthy/, 'it starts once the database answers');
  assert.match(compose, /restart: on-failure:5/);
  const nginx = fs.readFileSync(path.join(dir, '.ddev', 'nginx_full', 'nginx-site.conf'), 'utf8');
  assert.match(nginx, /proxy_pass http:\/\/metabase:3000;/);
  assert.match(nginx, /proxy_set_header X-Forwarded-Proto \$forwarded_proto;/, 'the scheme the router saw, so the cookies are Secure on https');
  assert.doesNotMatch(nginx, /ddev-generated/);
  assert.match(r.calls, /ddev config --project-type=php --docroot= --database=postgres:17 --project-name=mb2 --auto[\s\S]*ddev start -y\n[\s\S]*healthy [\s\S]*admin_call admin\n[\s\S]*admin_call sample/);
  assert.match(r.calls, /^rt_memory metabase 1536m\nrt_memory web 512m\nrt_memory db 384m$/m, 'the app, DDEV\'s web container and the database capped through the core');
  assert.match(r.stdout, /its admin made, the sample "Allotment Society" connected/);
});

test('an admin that cannot be made stops the build, and says so', () => {
  const { root, scripts } = workspace('drupal');
  const r = bash(`${HEALTHY} metabase_build`, { WORKSPACE_SCRIPTS: scripts, WORKSPACE_ROOT: root, doc_name: 'dev', PROJECT_NAME: 'mb3', INSTALL: 'yes', FAIL: 'admin' });
  assert.strictEqual(r.status, 1);
  assert.match(r.stdout, /admin could not be made through its setup API: do not leave the project running with its setup open/);
});

test('an older Workspace, without the core\'s memory limit: said, before anything is made', () => {
  const { root, scripts } = workspace('drupal');
  const r = bash('unset -f rt_memory ; metabase_build', { WORKSPACE_SCRIPTS: scripts, WORKSPACE_ROOT: root, doc_name: 'dev', PROJECT_NAME: 'mb6' });
  assert.strictEqual(r.status, 1);
  assert.match(r.stdout, /needs Webship Workspace 1\.0\.60 or newer/);
  assert.doesNotMatch(r.calls, /ddev config/);
});

test('a bad name or an unproven runtime stop the build before anything is made', () => {
  const { root, scripts } = workspace('drupal');
  const r = bash('metabase_build', { WORKSPACE_SCRIPTS: scripts, WORKSPACE_ROOT: root, doc_name: 'dev', PROJECT_NAME: 'Bad_Name' });
  assert.strictEqual(r.status, 1);
  assert.doesNotMatch(r.calls, /drop_database|ddev config/);
  const l = bash('runtime_of() { echo lando ; } ; metabase_build', { WORKSPACE_SCRIPTS: scripts, WORKSPACE_ROOT: root, doc_name: 'dev', PROJECT_NAME: 'mb4' });
  assert.match(l.stdout, /not proven for it yet/);
});

for (const rt of ['docker', 'podman', 'kubernetes']) {
  test(`on ${rt}: the image as the stack, its own start as the server, the sample in the project's folder, the database capped`, () => {
    const { root, scripts } = workspace('drupal');
    const stubs = `runtime_of() { echo ${rt} ; } ; rt_url() { echo http://127.0.0.1:8600 ; } ; rt_claim() { echo "rt_claim $*" >> "$LOG" ; } ; rt_stack() { echo "rt_stack $*" >> "$LOG" ; } ; rt_serve() { echo "rt_serve $*" >> "$LOG" ; } ; rt_web_build() { echo "rt_web_build $1: $(grep -v '^#' | tr '\\n' ' ')" >> "$LOG" ; } ;`;
    const r = bash(`${stubs} ${HEALTHY} metabase_build`, { WORKSPACE_SCRIPTS: scripts, WORKSPACE_ROOT: root, doc_name: 'dev', PROJECT_NAME: 'mb5', INSTALL: 'yes' });
    assert.strictEqual(r.status, 0, r.stdout + r.stderr);
    assert.match(r.calls, /ddev config --project-type=generic --webserver-type=generic --docroot= --database=postgres:17 --project-name=mb5/);
    assert.match(r.calls, /^rt_claim metabase$/m);
    assert.ok(r.calls.includes(`rt_stack image ${IMAGE}\n`));
    assert.match(r.calls, /^rt_web_build metabase: ENTRYPOINT \[\] $/m);
    const serve = (r.calls.match(/^rt_serve 3000 (.*)$/m) || [])[1] || '';
    assert.match(serve, /^set -a ; \. \.\/\.webship-metabase\/metabase\.env ; set \+a ; cd \/tmp && /, 'its settings from the project\'s file, from a folder its user may write');
    assert.match(serve, /\/app\/run_metabase\.sh & pid=\$! ; wait \$\{pid\} && exit 0/, 'the image\'s own start');
    assert.match(serve, /\[ \$\{n\} -ge 5 \] && exit 1/, 'tried again after a stop, five times at most');
    assert.match(serve, /trap 'kill -TERM \$\{pid\}/, 'a stop of the container stops the app');
    assert.strictEqual(spawnSync('bash', ['-n', '-c', serve]).status, 0, 'the serve line parses');
    assert.match(r.calls, /^rt_memory web 1536m\nrt_memory mail 128m\nrt_memory db 384m$/m, 'the app, the stack\'s mail catcher and the database capped');
    assert.match(r.calls, /^admin_call admin$/m, 'the admin made through the app\'s setup API');
    assert.match(r.calls, /^sample_path \/var\/www\/html\/\.webship-metabase\/sample\/allotment\.sqlite$/m, 'the app reads the sample in the project\'s folder');
    assert.match(fs.readFileSync(path.join(root, 'dev', 'mb5', '.webship-metabase', 'metabase.env'), 'utf8'), /^MB_SITE_URL=http:\/\/127\.0\.0\.1:8600$/m, 'its own address on that runtime');
    assert.doesNotMatch(r.calls + r.stdout, /ddev\.site/);
  });
}

test('the admin script makes the admin through the setup API once, connects the sample, and never takes a password from a command line', async () => {
  const py = read('scripts/metabase-admin.py');
  assert.doesNotMatch(py, /sys\.argv\[[4-9]\]|os\.environ|getenv/, 'nothing secret from a command line or the environment');
  assert.match(py, /'\/api\/setup'/);
  assert.doesNotMatch(py, /print\([^)]*(password|session|token)/i, 'it never prints a secret');
  // Against a stand-in of the app's API on this machine: the setup done once, kept after; the sample connected once.
  let admin: string | null = null;
  const sessions = new Set<string>();
  const databases: any[] = [];
  let setups = 0;
  const server = http.createServer((req, res) => {
    let body = '';
    req.on('data', (d) => { body += d; });
    req.on('end', () => {
      const data = body ? JSON.parse(body) : {};
      const ok = (o: any) => { res.writeHead(200); res.end(JSON.stringify(o)); };
      const signed = sessions.has(String(req.headers['x-metabase-session'] || ''));
      if (req.url === '/api/session/properties') ok({ 'setup-token': 'setup-tok', 'has-user-setup': admin !== null });
      else if (req.url === '/api/setup' && req.method === 'POST' && admin === null && data.token === 'setup-tok' && data.prefs.allow_tracking === false) { setups += 1; admin = data.user.password; ok({ id: 's0' }); }
      else if (req.url === '/api/session' && req.method === 'POST') { if (data.username === 'admin@example.com' && data.password === admin) { const id = `s${sessions.size + 1}`; sessions.add(id); ok({ id }); } else { res.writeHead(401); res.end('{}'); } }
      else if (req.url === '/api/session' && req.method === 'DELETE') { sessions.delete(String(req.headers['x-metabase-session'])); res.writeHead(204); res.end(); }
      else if (!signed) { res.writeHead(401); res.end('{}'); }
      else if (req.url === '/api/setting/anon-tracking-enabled') { res.writeHead(204); res.end(); }
      else if (req.url === '/api/database' && req.method === 'GET') ok({ data: databases });
      else if (req.url === '/api/database' && req.method === 'POST') { databases.push({ id: 2, name: data.name, engine: data.engine, details: data.details }); ok(databases[databases.length - 1]); }
      else if (req.url === '/api/database/2/metadata') ok({ tables: [{}, {}, {}] });
      else { res.writeHead(404); res.end('{}'); }
    });
  });
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', () => resolve()));
  const port = (server.address() as any).port;
  const run = (args: string[], input: string) => new Promise<{ code: number | null; out: string }>((resolve) => {
    const { spawn } = require('child_process');
    const p = spawn('python3', ['-I', path.join(PKG, 'scripts', 'metabase-admin.py'), `http://127.0.0.1:${port}`, ...args], { stdio: ['pipe', 'pipe', 'pipe'] });
    let out = '';
    p.stdout.on('data', (d: Buffer) => { out += d; });
    p.stderr.on('data', (d: Buffer) => { out += d; });
    p.on('close', (code: number | null) => resolve({ code, out }));
    p.stdin.end(input);
  });
  const short = await run(['admin'], 'short\n');
  assert.notStrictEqual(short.code, 0, 'a short password is refused');
  assert.strictEqual(admin, null, 'and nothing is made with it');
  const first = await run(['admin'], 'Ws-the-new-admin-password\n');
  assert.strictEqual(first.code, 0, first.out);
  assert.match(first.out, /^admin made$/m);
  const again = await run(['admin'], 'Ws-the-new-admin-password\n');
  assert.match(again.out, /^admin kept$/m);
  assert.strictEqual(setups, 1, 'the setup is done once');
  const sample = await run(['sample', '/webship-sample/allotment.sqlite'], 'Ws-the-new-admin-password\n');
  assert.match(sample.out, /^sample connected$/m, sample.out);
  assert.deepStrictEqual(databases.map((d) => [d.name, d.engine, d.details.db]), [['Allotment Society', 'sqlite', '/webship-sample/allotment.sqlite']]);
  assert.match((await run(['sample', '/webship-sample/allotment.sqlite'], 'Ws-the-new-admin-password\n')).out, /^sample kept$/m);
  assert.strictEqual(databases.length, 1);
  assert.strictEqual(sessions.size, 0, 'every session it opened is ended');
  for (const r of [first, again, sample]) assert.ok(!r.out.includes('Ws-the-new-admin-password'), 'no password in its output');
  server.close();
});

test('the first feature names no platform in the words of a step', () => {
  const lines = read('testing/site.feature').split('\n').filter((l) => /^\s*(Given|When|Then|And|But) /.test(l));
  assert.ok(lines.length >= 6);
  for (const s of lines) assert.doesNotMatch(s.replace(/"[^"]*"/g, '""'), /metabase|java|clojure/i, s);
});
