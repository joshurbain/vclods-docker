#!/bin/sh
# Container side of docker_run_tests.sh.
# vclods/test/ from the working tree is mounted read-only at /mnt/test. Copy it over the image's /app/test, so local edits are
# tested without a rebuild, it sits one level below the framework, and tests can write fifos and scratch files.
set -e
rm -rf /app/test
cp -a /mnt/test /app/test
rm -rf /app/test/work
# --all-engines: trust this run's CA, so sqlcmd 18 verifies the SQL Server certificate (see docker_run_tests.sh)
if [ -s /mnt/engines_tls/ca.pem ] ; then
  cp /mnt/engines_tls/ca.pem /etc/pki/ca-trust/source/anchors/vclods-test-ca.pem
  update-ca-trust
fi
if [ "${NT_HOST_MODE:-0}" = 1 ] ; then
  # docker_run_tests.sh --host-mode: run the suite as on a Linux host. A host already runs a syslog daemon writing
  # /var/log/messages, so start one here first; NT_IN_IMAGE stays unset, so the image-only cases are skipped and
  # environment/requirements.sh checks everything a host needs.
  printf '%s\n' 'module(load="imuxsock")' 'module(load="builtin:omfile" Template="RSYSLOG_TraditionalFileFormat")' \
    '*.* /var/log/messages' >/etc/nt_host_rsyslog.conf
  rsyslogd -f /etc/nt_host_rsyslog.conf
  for i in 1 2 3 4 5 6 7 8 9 10 ; do [ -S /dev/log ] && break ; sleep 0.2 ; done
  exec ksh /app/test/run_tests.sh "$@"
fi
export NT_IN_IMAGE=1 # image-only cases run, and run_tests.sh starts its own rsyslogd
exec ksh /app/test/run_tests.sh "$@"
