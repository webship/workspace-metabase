#!/usr/bin/env bash

# workspace-name: Metabase (business intelligence)

# Installed by the Metabase plugin (plugins.sh --install metabase); __WORKSPACE__ is the workspace it was installed into.
#
# Run Metabase 0.65.8 from its open-source image (metabase/metabase, AGPL-3.0) by digest, with the project's
# PostgreSQL 17 as its application database. With --install its admin (admin@example.com) is made at the first start
# through its setup API, with the password in .webship-metabase/admin-password (0600), and a made-up sample database
# ("Allotment Society") is connected. The workspace is container-based (DDEV by default, at https://<name>.ddev.site);
# --runtime docker, podman or kubernetes builds it on Docker Compose, Podman or a Kubernetes cluster instead.

# Bootstrap.
# Find the workspace tooling from this script, so a fresh clone needs no setup.
WORKSPACE_SCRIPTS="${WORKSPACE_SCRIPTS:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../core/scripts" && pwd)}";
source ${WORKSPACE_SCRIPTS}/bootstrap.sh || exit 1 ;

# Load workspace settings.
eval $(parse_yaml ${WORKSPACE_CONFIG}/workspace.__WORKSPACE__.settings.yml);

# Distribution.
distribution_name="metabase";
distribution_title="Metabase";
distribution_webroot="";

ARGPARSE_DESCRIPTION="Build a ${distribution_title} project in __WORKSPACE__"
# The args file comes with the plugin: core/scripts/plugins/metabase/ is where plugins.sh --install puts it.
source ${WORKSPACE_SCRIPTS}/plugins/metabase/args/arg-metabase.sh || exit 1 ;

shift $#;

metabase_build ;
