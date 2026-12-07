#!/usr/bin/env bash

# Metabase for the Webship Workspace: run the business-intelligence app from its open-source image (metabase/metabase,
# AGPL-3.0) by digest, with the project's PostgreSQL as its application database, make its admin through its setup API
# (no setup wizard left open), connect a small made-up sample database, and wire the step pack for Metabase into the
# testing setup of such a project.
#
# Placed by `plugins.sh --install metabase` in core/scripts/plugins/metabase/functions/, where bootstrap sources it after
# the core's own functions. Everything runs in containers:
#   on DDEV        the image as a service of the project's own (.ddev/docker-compose.metabase.yaml: its Java server),
#                  DDEV's PostgreSQL 17 as its application database, and DDEV's nginx sending the project's address to
#                  it (the plugin's own nginx config, with the scheme the router saw: X-Forwarded-Proto);
#   elsewhere      the image as the runtime layer's generic stack (its web container), with the stack's PostgreSQL 17;
#                  the image's own start as the server, as the stack's user.
#
# The app is a Java server: its heap and the rest of its memory are set (JAVA_OPTS), so it stays under its container's
# cap. Its anonymous tracking, update check, embedding and event collector are off, so it makes no request elsewhere.
# Its first start opens a setup wizard to whoever comes first: the plugin closes it at once through the app's own API,
# from this machine (metabase-admin.py, Python's standard library), making the admin admin@example.com with the
# password in .webship-metabase/admin-password (0600), read on the script's input, never on a command line.
#
# The sample: "Allotment Society", a made-up allotment society (6 members, 7 plots, 10 harvests, nothing real), as a
# SQLite file the builder writes (.webship-metabase/sample/allotment.sqlite) and the app reads; on DDEV that folder
# alone is given to the app, read-only.
#
# The project's folder: .webship-metabase/ (0700): metabase.env (0600: the app's settings and its encryption key),
# admin-password (0600), metabase-admin.py, line, sample/ (0755: the sample database only).
#
# Its application database is PostgreSQL, the core's own: the row's Backup and Restore dump and load it as for any
# project. A project of this builder is recognised by its mark (.ddev/config.metabase.yaml on DDEV, `platform:
# metabase` in compose.yaml elsewhere), and these names are the ones the core's tools look for:
#   set_metabase_users          none by default
#   add_metabase_users          the user webship-viewer@example.com (not an admin), its password in .webship-metabase/
#   cancel_metabase_users       that user deactivated (the app keeps a user's history: it has no removal)
#   testing_configure_metabase  the step pack in the testing stack                      (cmd-tools-testing.sh <project>)
#   metabase_is_project

readonly METABASE_STEPS_PACKAGE='@webship-js/metabase-steps';
readonly METABASE_STEPS_VERSION='^2.0.0';

# The release the builder is proven with: the open-source image on Docker Hub, by digest (never metabase-enterprise,
# which is under a commercial licence). A newer one: put its name and digest here (and in the step pack's demo), and
# run its proofs (README). The name is written in full (docker.io/…): Podman takes no short name.
readonly METABASE_LINE='0.65.8';
readonly METABASE_IMAGE='docker.io/metabase/metabase@sha256:6ae46d8f7719fd38098cdd79183ded16efe364a74b877dbccad4557396cb32a4';   # v0.65.8
readonly METABASE_DATABASE='postgres:17';

readonly METABASE_PORT='3000';
readonly METABASE_OWN='.webship-metabase';
readonly METABASE_ADMIN='admin@example.com';
readonly METABASE_VIEWER='webship-viewer@example.com';
readonly METABASE_SAMPLE='Allotment Society';
readonly METABASE_RUNTIMES='ddev docker podman kubernetes';
# The containers' memory limits, through the core's runtime layer (rt_memory); a person's `memory:` in
# core/config/plugin.metabase.settings.yml wins. The app's heap is set below its cap: about 1.3 GB in use at rest in the
# step pack's demo runs, under 1536 MiB through its suites.
readonly METABASE_MEMORY='1536m';
readonly METABASE_HEAP='768m';
readonly METABASE_DB_MEMORY='384m';
readonly METABASE_MAIL_MEMORY='128m';
readonly METABASE_DDEV_WEB_MEMORY='512m';

# No default users.
function set_metabase_users() {
  users=();
}

function metabase_runtime() {
  if declare -f runtime_of > /dev/null ; then runtime_of ; else echo 'ddev' ; fi
}

function metabase_url() {
  if declare -f rt_url > /dev/null ; then rt_url ; else echo "https://${PROJECT_NAME}.ddev.site" ; fi
}

function metabase_is_project() {
  local project_path="$1";
  [ -f "${project_path}/.ddev/config.metabase.yaml" ] && return 0 ;
  declare -f rt_is_platform > /dev/null && rt_is_platform "${project_path}" metabase ;
}

function metabase_plugin_dir() {
  echo "${WORKSPACE_SCRIPTS}/plugins/metabase" ;
}

# Where the app reads the sample database, inside its container: on DDEV the sample folder alone, mounted read-only;
# elsewhere the project's folder, which the stack mounts at /var/www/html.
function metabase_sample_path() {
  if [ "${1:-ddev}" = ddev ] ; then echo '/webship-sample/allotment.sqlite' ;
  else echo "/var/www/html/${METABASE_OWN}/sample/allotment.sqlite" ; fi
}

# The app's settings (0600), read by its image's own start: the project's PostgreSQL as its application database
# (db/db/db, the core's), its encryption key for the passwords it keeps (made once), its address, its memory, and no
# request elsewhere.
#   metabase_write_env <project folder> <address>
function metabase_write_env() {
  local project_path="$1" address="$2" own ;
  own="${project_path}/${METABASE_OWN}" ;
  ( umask 077
    [ -s "${own}/encryption-key" ] || python3 -c 'import secrets; print(secrets.token_hex(32), end="")' > "${own}/encryption-key" ;
    [ -s "${own}/session-key" ] || python3 -c 'import secrets; print(secrets.token_hex(32), end="")' > "${own}/session-key" ;
    {
      echo "# The settings of the project's Metabase, written by the Metabase builder of the workspace; build again rather"
      echo "# than editing by hand."
      echo "MB_DB_TYPE=postgres"
      echo "MB_DB_HOST=db"
      echo "MB_DB_PORT=5432"
      echo "MB_DB_DBNAME=db"
      echo "MB_DB_USER=db"
      echo "MB_DB_PASS=db"
      echo "MB_ENCRYPTION_SECRET_KEY=$(cat "${own}/encryption-key")"
      # Its sessions signed with a key of their own (made once): without one, anyone who can read the database could
      # forge a session.
      echo "MB_SESSION_SECRET_KEY=$(cat "${own}/session-key")"
      echo "MB_JETTY_HOST=0.0.0.0"
      echo "MB_JETTY_PORT=${METABASE_PORT}"
      # Its own address: the links it makes, and (on https) its cookies flagged Secure with the proxy's X-Forwarded-Proto.
      echo "MB_SITE_URL=${address}"
      # The drivers it unpacks at its start, somewhere its user may write on every runtime.
      echo "MB_PLUGINS_DIR=/tmp/metabase-plugins"
      # Its memory: the heap and the rest set, so the JVM stays under the container's cap (rt_memory).
      echo "JAVA_OPTS=-Xmx${METABASE_HEAP} -XX:MaxMetaspaceSize=512m -XX:ReservedCodeCacheSize=128m -XX:MaxDirectMemorySize=64m -Xss512k -XX:+UseSerialGC"
      echo "MB_JETTY_MAXTHREADS=50"
      echo "MB_ASYNC_QUERY_THREAD_POOL_SIZE=10"
      # No request elsewhere: no anonymous tracking, no update check, no embedding, no event collector, and none of
      # its own sample content (the builder connects a made-up one of its own).
      echo "MB_ANON_TRACKING_ENABLED=false"
      echo "MB_CHECK_FOR_UPDATES=false"
      echo "MB_SNOWPLOW_AVAILABLE=false"
      echo "MB_ENABLE_EMBEDDING=false"
      echo "MB_LOAD_SAMPLE_CONTENT=false"
    } > "${own}/metabase.env"
  ) ;
}

# The builder's own files: the admin's password (made once, kept on later builds), the line, the admin's script, and
# the sample database (written again from the plugin's made-up data on every build).
function metabase_write_own() {
  local project_path="$1" own from ;
  own="${project_path}/${METABASE_OWN}" ; from="$(metabase_plugin_dir)" ;
  mkdir -p -m 700 "${own}" && chmod 700 "${own}" || return 1 ;
  ( umask 077
    # The app's password rules ask for a digit: the made password always has some.
    [ -s "${own}/admin-password" ] || python3 -c 'import secrets; print("Ws-" + secrets.token_urlsafe(18) + "-" + str(secrets.randbelow(900) + 100), end="")' > "${own}/admin-password" ;
    printf '%s\n' "${METABASE_LINE}" > "${own}/line" ;
  ) || return 1 ;
  cp "${from}/metabase-admin.py" "${own}/" || return 1 ;
  mkdir -p "${own}/sample" && chmod 755 "${own}/sample" || return 1 ;
  rm -f "${own}/sample/allotment.sqlite" ;
  python3 -I -c 'import sqlite3, sys; c = sqlite3.connect(sys.argv[1]); c.executescript(open(sys.argv[2]).read()); c.commit(); c.close()' \
    "${own}/sample/allotment.sqlite" "${from}/allotment.sql" || return 1 ;
  chmod 644 "${own}/sample/allotment.sqlite" ;
}

function metabase_write_ddev_config() {
  local project_path="$1" ;
  mkdir -p "${project_path}/.ddev/nginx_full" || return 1 ;
  {
    echo "# Metabase in this project: its open-source image as a service of the project's own, its application database"
    echo "# DDEV's PostgreSQL, the project's address sent to it by DDEV's nginx (nginx_full/nginx-site.conf). Written by the"
    echo "# Metabase builder of the workspace; build again rather than editing by hand."
    echo "services:"
    echo "  metabase:"
    echo "    container_name: ddev-\${DDEV_SITENAME}-metabase"
    echo "    image: ${METABASE_IMAGE}"
    # Its start checks the database at once: it waits for DDEV's database to be healthy, and starts again on a failure
    # (a few times), so the project's address always has it behind it.
    echo "    restart: on-failure:5"
    echo "    env_file:"
    echo "      - ../${METABASE_OWN}/metabase.env"
    echo "    volumes:"
    echo "      # The sample database only, read-only (never the folder of the project's secrets)."
    echo "      - ../${METABASE_OWN}/sample:/webship-sample:ro"
    echo "    depends_on:"
    echo "      db:"
    echo "        condition: service_healthy"
    echo "    labels:"
    echo "      com.ddev.site-name: \${DDEV_SITENAME}"
    echo "      com.ddev.approot: \${DDEV_APPROOT}"
  } > "${project_path}/.ddev/docker-compose.metabase.yaml" ;
  {
    echo "# Metabase in this project (docker-compose.metabase.yaml). Written by the Metabase builder of the workspace."
    echo "webimage_extra_packages: []"
  } > "${project_path}/.ddev/config.metabase.yaml" ;
  cat > "${project_path}/.ddev/nginx_full/nginx-site.conf" <<NGINX
# The project's address sent to Metabase (the service metabase, port ${METABASE_PORT}). Written by the Metabase builder of
# the workspace (not by DDEV: no generated mark, so DDEV keeps it); build again rather than editing by hand.
server {
    listen 80 default_server;
    listen 443 ssl default_server;

    ssl_certificate /etc/ssl/certs/master.crt;
    ssl_certificate_key /etc/ssl/certs/master.key;

    include /etc/nginx/monitoring.conf;

    client_max_body_size 20m;
    error_log /dev/stdout info;
    access_log /var/log/nginx/access.log;

    # DDEV's router ends TLS and comes here over plain http: the scheme the app is told is the router's own
    # (X-Forwarded-Proto), else this server's. The app flags its cookies Secure on https.
    set \$forwarded_proto \$scheme;
    if (\$http_x_forwarded_proto) {
        set \$forwarded_proto \$http_x_forwarded_proto;
    }

    location / {
        proxy_pass http://metabase:${METABASE_PORT};
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host \$host;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
        proxy_set_header X-Forwarded-Host \$host;
        proxy_read_timeout 300s;
        proxy_max_temp_file_size 0;
    }

    include /etc/nginx/common.d/*.conf;
    include /mnt/ddev_config/nginx/*.conf;
}
NGINX
}

function metabase_runtime_config() {
  rt_claim metabase || return 1 ;
  rt_stack image "${METABASE_IMAGE}" || return 1 ;
  # On the stack the image runs as the stack's user, from the image's own start (it runs the server itself when it
  # is not root); the image's entry point (its init) is not needed.
  printf '%s\n' "# The image's own start is the serve line; its entry point is not needed." 'ENTRYPOINT []' \
    | rt_web_build metabase || return 1 ;
  rt_serve "${METABASE_PORT}" "$(metabase_serve_line)" ;
}

# The command the web container runs off DDEV, from the project's root in it: the image's own start, its settings from
# the project's file, from a folder its user may write. The app stops for good when its database goes away as it
# starts (a Restore swaps the database under it), and the stack's web container is not started again by itself: the
# start is tried again, up to five times, and a stop of the container stops the app.
function metabase_serve_line() {
  echo "set -a ; . ./${METABASE_OWN}/metabase.env ; set +a ; cd /tmp && n=0 ; trap 'kill -TERM \${pid} 2> /dev/null ; wait \${pid} ; exit 143' TERM INT ; while : ; do /app/run_metabase.sh & pid=\$! ; wait \${pid} && exit 0 ; n=\$((n + 1)) ; [ \${n} -ge 5 ] && exit 1 ; echo \"Metabase stopped; starting it again (\${n} of 4) in 5 s.\" ; sleep 5 ; done" ;
}

# The containers' memory limits (rt_memory): the app's (the service metabase on DDEV, the stack's web container
# elsewhere), the database's and, off DDEV, the stack's mail catcher's.
function metabase_memory() {
  if [ "${1:-ddev}" = ddev ] ; then
    rt_memory metabase "${METABASE_MEMORY}" || return 1 ;
    rt_memory web "${METABASE_DDEV_WEB_MEMORY}" || return 1 ;
  else
    rt_memory web "${METABASE_MEMORY}" || return 1 ;
    rt_memory mail "${METABASE_MAIL_MEMORY}" || return 1 ;
  fi
  rt_memory db "${METABASE_DB_MEMORY}" ;
}

# The plugin's script against the app's own API, from this machine, its input from the caller (passwords and a user's
# e-mail, never on a command line).   metabase_admin_call <project folder> <command> [<argument>] < input
#   command: admin (make the admin through the setup API, once), sample (connect the sample database at the path
#   given), viewer (make or set again the user who is not an admin), remove (deactivate it)
function metabase_admin_call() {
  local project_path="$1" command="$2" argument="${3:-}" url ;
  url="$(cd "${project_path}" && PROJECT_NAME="$(basename "${project_path}")" metabase_url)" ;
  python3 -I "${project_path}/${METABASE_OWN}/metabase-admin.py" "${url}" "${command}" ${argument:+"${argument}"} ;
}

# Make the admin with the password in the project's file (once; a later build keeps it), and connect the sample.
function metabase_admin_password() {
  local project_path="$1" runtime="${2:-$(metabase_runtime)}" ;
  metabase_admin_call "${project_path}" admin < "${project_path}/${METABASE_OWN}/admin-password" | grep -qE '^admin (made|kept)$' || return 1 ;
  metabase_admin_call "${project_path}" sample "$(metabase_sample_path "${runtime}")" < "${project_path}/${METABASE_OWN}/admin-password" | grep -qE '^sample (connected|kept)$' ;
}

# Make (or set again) the user who is not an admin, or deactivate it: the admin's password, then its e-mail and
# password on the input.   metabase_user <project folder> <e-mail> <viewer|remove> [<password file>]
function metabase_user() {
  local project_path="$1" email="$2" role="$3" file="${4:-}" ;
  {
    cat "${project_path}/${METABASE_OWN}/admin-password" ; printf '\n%s\n' "${email}" ;
    if [ -n "${file}" ] ; then cat "${file}" ; fi ; printf '\n' ;
  } | metabase_admin_call "${project_path}" "${role}" | grep -qE "^(made|removed) ${email}$" ;
}

# The app answers its health check, from this machine.
function metabase_healthy() {
  local project_path="$1" url ;
  url="$(cd "${project_path}" && PROJECT_NAME="$(basename "${project_path}")" metabase_url)" ;
  curl -ks --max-time 10 "${url}/api/health" 2> /dev/null | grep -q '"status":"ok"' ;
}

# Wait for the app to answer, up to 10 minutes (its first start makes its tables in the database).
function metabase_wait() {
  local project_path="$1" attempt ;
  for attempt in $(seq 1 120) ; do
    metabase_healthy "${project_path}" && return 0 ;
    sleep 5 ;
  done
  echo "Metabase does not answer its health check." ;
  return 1 ;
}

function metabase_build() {
  trim_project_name ;
  local base_url runtime ;
  runtime="$(metabase_runtime)" ;
  if [ "${RUNTIME:-_none_}" != '_none_' ] && [ "${RUNTIME}" != "${runtime}" ] ; then
    echo "--runtime ${RUNTIME} needs a Webship Workspace with the container runtimes (webship/workspace#694): update the workspace, or build on DDEV." ;
    exit 1 ;
  fi
  case " ${METABASE_RUNTIMES} " in
    *" ${runtime} "*) ;;
    *) echo "Metabase builds on DDEV, Docker Compose, Podman and Kubernetes for now (--runtime ddev, docker, podman or kubernetes), not on ${runtime}: that runtime is not proven for it yet. Nothing was changed." ; exit 1 ;;
  esac
  if ! declare -F rt_memory > /dev/null ; then
    echo "Metabase's containers are capped through the core's runtime layer: it needs Webship Workspace 1.0.60 or newer. Update the workspace. Nothing was changed." ;
    exit 1 ;
  fi
  if [ ${#PROJECT_NAME} -gt 40 ] || ! [[ "${PROJECT_NAME}" =~ ^[a-z0-9][a-z0-9-]*$ ]] ; then
    echo "The project name ${PROJECT_NAME} must be small letters, digits and dashes (its address and its containers take it). Nothing was changed." ;
    exit 1 ;
  fi
  local project_path="${WORKSPACE_ROOT}/${doc_name}/${PROJECT_NAME}" ;

  cd ${WORKSPACE_ROOT}/${doc_name} || exit 1 ;
  drop_database ;
  rm -rf "${PROJECT_NAME:?}" ;
  mkdir -p "${PROJECT_NAME}" ;
  cd "${project_path}" || exit 1 ;

  if [ "${runtime}" == 'ddev' ] ; then
    ddev config --project-type=php --docroot="" --database="${METABASE_DATABASE}" --project-name=${PROJECT_NAME} --auto < /dev/null || exit 1 ;
  else
    ddev config --project-type=generic --webserver-type=generic --docroot="" --database="${METABASE_DATABASE}" --project-name=${PROJECT_NAME} --auto < /dev/null || exit 1 ;
  fi
  metabase_write_own "${project_path}" || { echo "Metabase's own files could not be written." ; exit 1 ; } ;
  if [ "${runtime}" == 'ddev' ] ; then
    metabase_write_ddev_config "${project_path}" || exit 1 ;
  else
    metabase_runtime_config || { echo "Metabase's stack could not be written through the runtime layer." ; exit 1 ; } ;
  fi
  base_url="$(metabase_url)" ;
  metabase_write_env "${project_path}" "${base_url}" || { echo "Metabase's settings could not be written." ; exit 1 ; } ;
  metabase_memory "${runtime}" || { echo "Metabase's memory limits could not be written through the runtime layer." ; exit 1 ; } ;

  if [ "${INSTALL}" == 'yes' ] ; then
    echo "Starting the project: Metabase ${METABASE_LINE} with PostgreSQL 17${runtime:+ on ${runtime}}; its first start makes its tables." ;
    ddev_up start -y < /dev/null || exit 1 ;
    metabase_wait "${project_path}" || exit 1 ;
    metabase_admin_password "${project_path}" "${runtime}" || { echo "Metabase's admin could not be made through its setup API: do not leave the project running with its setup open." ; exit 1 ; } ;
    echo "${doc_name} ${PROJECT_NAME} is served: Metabase ${METABASE_LINE}, its admin made, the sample \"${METABASE_SAMPLE}\" connected." ;
    echo "Go to ${base_url}   (sign in as ${METABASE_ADMIN}; its password is in ${METABASE_OWN}/admin-password)" ;
  else
    echo "${doc_name} ${PROJECT_NAME} is ready: Metabase ${METABASE_LINE}, at ${base_url} once started; build with --install to make its admin (its setup is open to whoever comes first until then)." ;
  fi
  [ "${LAUNCH}" == 'yes' ] && ddev launch ;
  cd ${WORKSPACE_ROOT}/${doc_name};
}

function add_metabase_users() {
  local project_path="${WORKSPACE_ROOT}/${doc_name}/${PROJECT_NAME}" own ;
  own="${project_path}/${METABASE_OWN}" ;
  ( umask 077 ; python3 -c 'import secrets; print("Ws-" + secrets.token_urlsafe(15) + "-" + str(secrets.randbelow(900) + 100), end="")' > "${own}/webship-viewer-password" ) || return 1 ;
  metabase_user "${project_path}" "${METABASE_VIEWER}" viewer "${own}/webship-viewer-password" || { echo "  The user ${METABASE_VIEWER} could not be made." ; return 1 ; } ;
  echo "  The user ${METABASE_VIEWER} is made (not an admin: it asks questions and changes no setting); its password is in ${METABASE_OWN}/webship-viewer-password." ;
}

function cancel_metabase_users() {
  local project_path="${WORKSPACE_ROOT}/${doc_name}/${PROJECT_NAME}" ;
  metabase_user "${project_path}" "${METABASE_VIEWER}" remove \
    || { echo "  The user ${METABASE_VIEWER} could not be deactivated." ; return 1 ; } ;
  rm -f "${project_path}/${METABASE_OWN}/webship-viewer-password" ;
  echo "  The user ${METABASE_VIEWER} is deactivated (the app keeps a user's history: it has no removal)." ;
}

# ---------------------------------------------------------------------------------------------------------------------
# The step pack in the testing stack
# ---------------------------------------------------------------------------------------------------------------------

# The step pack in the testing stack of a project of this builder: the pack in package.json, its step definitions in
# cucumber.js after webship-js's own, the project's address where the scaffold has its placeholder, and its settings:
# the admin's e-mail and the project's file of its password (read at the run, never written into cucumber.js). Every
# part is skipped when it is already done.
function testing_configure_metabase() {
  local project_path="$1" address ;
  metabase_is_project "${project_path}" || return 0 ;
  if [ ! -f "${project_path}/cucumber.js" ] || [ ! -f "${project_path}/package.json" ] ; then
    echo "  Metabase: cucumber.js is not here yet — run the testing setup again once webship-js is scaffolded." ;
    return 1 ;
  fi
  address="$(cd "${project_path}" && PROJECT_NAME="${PROJECT_NAME:-$(basename "${project_path}")}" metabase_url)" ;
  echo "Adding the step pack for Metabase (${METABASE_STEPS_PACKAGE} ${METABASE_STEPS_VERSION}).";
  python3 - "${project_path}" "${METABASE_STEPS_PACKAGE}" "${METABASE_STEPS_VERSION}" "${address}" "${METABASE_OWN}" "${METABASE_ADMIN}" <<'PYEOF' || return 1
import json, re, sys

project, pack, version, address, own, admin = sys.argv[1:7]

pkg_file = project + '/package.json'
pkg = json.load(open(pkg_file))
if pack not in pkg.get('dependencies', {}) and pack not in pkg.get('devDependencies', {}):
    pkg.setdefault('devDependencies', {})[pack] = version
    open(pkg_file, 'w').write(json.dumps(pkg, indent=2) + '\n')
    print('  package.json: %s %s' % (pack, version))

cucumber_file = project + '/cucumber.js'
src = open(cucumber_file).read()
before = src

if ('node_modules/%s/' % pack) not in src:
    entry = "'node_modules/%s/tests/step-definitions/*.js'," % pack
    core = re.search(r"^([ \t]*)'node_modules/webship-js/tests/step-definitions/[^']*',.*$", src, re.M)
    opening = re.search(r"^([ \t]*)require:[ \t]*\[[ \t]*$", src, re.M)
    if core:
        src = src[:core.end()] + '\n' + core.group(1) + entry + src[core.end():]
    elif opening:
        src = src[:opening.end()] + '\n' + opening.group(1) + '  ' + entry + src[opening.end():]
    else:
        sys.exit("  cucumber.js has no require list this can add to. Add this line to it:\n    " + entry)
    print('  cucumber.js: the step definitions of %s' % pack)

wp = re.search(r"^([ \t]*)worldParameters:[ \t]*\{[ \t]*$", src, re.M)
if wp and not re.search(r"^\s*businessIntelligence:\s*\{", src, re.M):
    indent = wp.group(1) + '  '
    lines = ["// Metabase: its admin, and the project's file of the admin's password (read at the run, never written here).",
             "businessIntelligence: {",
             "  email: %s," % json.dumps(admin),
             "  passwordFile: process.env.METABASE_PASSWORD_FILE || require('path').join(__dirname, '%s/admin-password')," % own,
             "},"]
    src = src[:wp.end()] + '\n' + '\n'.join(indent + l for l in lines) + src[wp.end():]
    print("  cucumber.js: the admin and the file of its password")

placeholder = "process.env.LAUNCH_URL || 'http://localhost:8080'"
if address and placeholder in src:
    src = src.replace(placeholder, "process.env.LAUNCH_URL || '%s'" % address)
    print('  cucumber.js: the address of the app (%s)' % address)

if src != before:
    open(cucumber_file, 'w').write(src)
PYEOF
  local feature="$(metabase_plugin_dir)/site.feature" ;
  if [ -f "${feature}" ] && [ ! -f "${project_path}/tests/features/site.feature" ] ; then
    mkdir -p "${project_path}/tests/features" && cp "${feature}" "${project_path}/tests/features/site.feature" && echo "  tests/features/site.feature: a first feature" ;
  fi
}
