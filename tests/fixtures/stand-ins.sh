# Stand-ins for the commands the Metabase plugin's functions run, for its tests: ddev and the core's helpers, each call
# written to $LOG. Nothing here reaches a container or the network: the plugin's script against the app's API is stood
# in for (metabase_admin_call), its input written to $LOG.input.
#   FAIL   start: the project does not start;  admin: the default password cannot be replaced

trim_project_name() { :; }
drop_database() { echo "drop_database" >> "${LOG}" ; }
ddev_up() { ddev "$@" ; }
export_project_db() { echo "export_project_db $*" >> "${LOG}" ; }
ddev() {
  echo "ddev $*" >> "${LOG}" ;
  [ "$1" = start ] && [ "${FAIL:-}" = start ] && return 1 ;
  return 0 ;
}
rt_memory() { echo "rt_memory $*" >> "${LOG}" ; }
