FROM oraclelinux:8

RUN dnf -y update && dnf clean all && \
    dnf install -y python3 python3-pip git findutils gettext ksh mysql which rsyslog sudo passwd \
                   logrotate postgresql psmisc sshpass epel-release jq

# Install SQL Server tools 18 (sqlcmd) — published for both amd64 and arm64.
# NOTE: sqlcmd 18 encrypts and validates the server certificate by default. For servers
# with a private CA, add the CA cert to /etc/pki/ca-trust/source/anchors/ and run update-ca-trust.
RUN curl -o /etc/yum.repos.d/msprod.repo https://packages.microsoft.com/config/rhel/8/prod.repo && \
    ACCEPT_EULA=Y dnf install -y mssql-tools18 unixODBC-devel && \
    dnf clean all && \
    ln -s /opt/mssql-tools18/bin/sqlcmd /usr/local/bin/sqlcmd

# The framework comes from the vclods submodule's working tree
WORKDIR /app/scripts
COPY ./vclods /app

RUN dnf install -y oracle-instantclient-release-23ai-el8 && \
    dnf install -y oracle-instantclient-basic oracle-instantclient-sqlplus oracle-instantclient-tools && \
    dnf clean all && \
    mkdir -p /app/oracle_config

# TNS_ADMIN points Oracle Net at the bind-mounted config dir (tnsnames.ora, sqlnet.ora, wallets)
ENV PATH="/usr/lib/oracle/23/client64/bin:$PATH" \
    TNS_ADMIN=/app/oracle_config

RUN chmod +x /app/INSTALL.sh /app/test/run_tests.sh && \
    /app/INSTALL.sh

RUN touch /app/test/secure_config

COPY ./docker-entrypoint.sh /
RUN chmod 755 /docker-entrypoint.sh

# Override at build time with: docker build --build-arg VCLODS_USER_PASSWORD=yourpassword
ARG VCLODS_USER_PASSWORD=r3@llyl4m3p@55w0rd
RUN useradd -m -s /bin/bash -G wheel vclods && \
    echo "vclods:${VCLODS_USER_PASSWORD}" | chpasswd && \
    chown vclods:root -R /app

# Connection config — override at runtime with: docker run -e VCLOD_HOST=... -e VCLOD_PASSWORD=...
ENV VCLOD_ENGINE=mysql
ENV VCLOD_HOST=host.docker.internal
ENV VCLOD_USER=root
ENV VCLOD_PASSWORD=r3@llyl4m3p@55w0rd
ENV VCLOD_DB=information_schema
ENV OPERATIONS_EMAIL="username@example.com"

# Allow cleartext passwords for legacy connections
ENV LIBMYSQL_ENABLE_CLEARTEXT_PLUGIN=y

ENTRYPOINT ["/docker-entrypoint.sh"]
CMD ["vclods"]
