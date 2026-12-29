#!/bin/bash
# Builds the VCLODs image (Dockerfile, framework from the vclods submodule's working tree), starts MariaDB and Postgres
# next to it (test_infra/docker-compose.yml), runs the framework's test suites (vclods/test/run_tests.sh), and removes
# the stack. Results of the last run are left in vclods/test/work/.
# Usage: ./docker_run_tests.sh [--all-engines] [--host-mode] [--strict-coverage] [one test, path relative to vclods/test/]
#   --all-engines  also start real SQL Server and Oracle and run suites/engines against them (slower: several GB of images,
#                  a few minutes of startup; SQL Server runs under amd64 emulation on arm64 hosts)
#   --host-mode    run the suite as on a Linux host without Docker (image-only cases skipped, host requirements
#                  checked); checks that vclods/test/run_tests.sh works outside the image
# Exit code: 0 all passed, 1 at least one ---FAILED line, 2 the stack could not be built or started.
# Environment: VCLODS_ARCH=amd64|arm64 forces the platform; MARIADB_TAG / POSTGRES_TAG / MSSQL_TAG / ORACLE_TAG pick
# the database images.
set -u
cd "$(dirname "$0")" || exit 2
[ -f vclods/vclod_do_dir ] || { echo >&2 "The vclods submodule is empty: git submodule update --init vclods"; exit 2; }
[ -f vclods/test/run_tests.sh ] || { echo >&2 "vclods/test/run_tests.sh is missing: this vclods commit predates the suite layout"; exit 2; }

if docker compose version >/dev/null 2>&1; then
  DC=(docker compose)
elif command -v docker-compose >/dev/null 2>&1; then
  DC=(docker-compose)
else
  echo >&2 "Docker Compose is required (docker compose or docker-compose)"; exit 2
fi
DC+=(-f test_infra/docker-compose.yml) # its relative paths resolve from test_infra/
TLS_DIR=test_infra/.engines_tls # per-run CA and SQL Server certificate (gitignored, removed at the end)

case "${VCLODS_ARCH:-}" in
  '') ;;
  amd64|x86_64)  export DOCKER_DEFAULT_PLATFORM="linux/amd64" ;;
  arm64|aarch64) export DOCKER_DEFAULT_PLATFORM="linux/arm64" ;;
  *) echo >&2 "Unknown architecture: $VCLODS_ARCH"; exit 2 ;;
esac

ALL_ENGINES=0 ; HOST_MODE=0 ; args=()
for a in "$@" ; do
  case "$a" in --all-engines) ALL_ENGINES=1 ;; --host-mode) HOST_MODE=1 ;; *) args+=("$a") ;; esac
done

# The databases only live for this run, so they get passwords that only live for this run.
# SQL Server requires upper and lower case, digits and a symbol; Oracle passwords stay alphanumeric.
NT_MARIADB_PASSWORD="$(openssl rand -hex 16)" || exit 2
NT_POSTGRES_PASSWORD="$(openssl rand -hex 16)" || exit 2
NT_MSSQL_SA_PASSWORD="Nt-$(openssl rand -hex 12)-Sa9" || exit 2
NT_MSSQL_APP_PASSWORD="Nt-$(openssl rand -hex 12)-Ap9" || exit 2
NT_ORACLE_PASSWORD="Nt$(openssl rand -hex 12)" || exit 2
NT_ORACLE_APP_PASSWORD="Nt$(openssl rand -hex 12)" || exit 2
export NT_MARIADB_PASSWORD NT_POSTGRES_PASSWORD NT_MSSQL_SA_PASSWORD NT_MSSQL_APP_PASSWORD NT_ORACLE_PASSWORD NT_ORACLE_APP_PASSWORD

mkdir -p vclods/test/work
rm -rf "$TLS_DIR" ; mkdir -p "$TLS_DIR"
cleanup() { "${DC[@]}" --profile all-engines down -v --remove-orphans >/dev/null 2>&1; rm -rf "$TLS_DIR"; }
trap cleanup EXIT

if [ "$ALL_ENGINES" -eq 1 ] ; then
  # A CA and a SQL Server certificate for this run only (2 days, name "mssql"). The test container trusts the CA,
  # so sqlcmd 18 checks the server certificate as it would in production.
  ( cd "$TLS_DIR" &&
    printf '%s\n' '[req]' 'distinguished_name=dn' '[dn]' '[v3_ca]' 'basicConstraints=critical,CA:TRUE' \
      'keyUsage=critical,keyCertSign,cRLSign' 'subjectKeyIdentifier=hash' >ca.cnf &&
    printf '%s\n' 'subjectAltName=DNS:mssql' 'extendedKeyUsage=serverAuth' 'keyUsage=critical,digitalSignature,keyEncipherment' >server.ext &&
    openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj '/CN=vclods test CA' -config ca.cnf -extensions v3_ca \
      -keyout ca.key -out ca.pem 2>/dev/null &&
    openssl req -newkey rsa:2048 -nodes -subj '/CN=mssql' -keyout mssql.key -out mssql.csr 2>/dev/null &&
    openssl x509 -req -in mssql.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 2 -extfile server.ext -out mssql.pem 2>/dev/null &&
    rm -f ca.key mssql.csr ca.srl && chmod 644 mssql.key ) || { echo >&2 "Could not make the SQL Server test certificate"; exit 2; }
  echo >&2 "Starting SQL Server and Oracle (first start can take several minutes)"
  if ! "${DC[@]}" --profile all-engines up -d --wait mssql oracle ; then
    for svc in mssql oracle ; do
      id="$("${DC[@]}" --profile all-engines ps -aq "$svc")"
      echo >&2 "===== $svc: $(docker inspect --format '{{.State.Status}} health={{if .State.Health}}{{.State.Health.Status}}{{end}}' "$id" 2>&1)"
      docker inspect --format '{{if .State.Health}}{{range .State.Health.Log}}{{.ExitCode}} {{.Output}}{{end}}{{end}}' "$id" 2>&1 | tail -5 >&2
      "${DC[@]}" --profile all-engines logs --no-log-prefix "$svc" 2>&1 |
        grep -iE 'ready for client|listening|tls|certificat|encrypt|error|fail|denied' | grep -v 'informational message only' | tail -25 >&2
    done
    exit 2
  fi
fi

"${DC[@]}" build tests || exit 2
# -T: no terminal, so the framework behaves as it does under cron (no echo to stdout, alerts enabled).
"${DC[@]}" run --rm -T -e NT_ALL_ENGINES="$ALL_ENGINES" -e NT_HOST_MODE="$HOST_MODE" tests sh /mnt/test_infra/docker_entry.sh ${args[@]+"${args[@]}"}
