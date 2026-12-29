# Docker-based VCLODS (Variable Configuration Locking Operation Destination Scripts `ksh` Framework)
Building off [this great project](https://github.com/cstobey/vclods), we add [Docker](https://www.docker.com/get-started/) containerization to the project for quick development and security purposes.


### Layout
```
Dockerfile             # Infrastructure necessary to use VCLODs software, as well as mysql-client / psql / sqlcmd / sqlplus
docker-entrypoint.sh   # When CMD is "vclods": writes /etc/vclods from env vars, starts rsyslogd, drops to bash
docker_run_tests.sh    # Runs the framework's suites in a throwaway stack
full_build.sh          # Removes old container, build a new one, run it, and starts a shell into the container
vclods/                # submodule: the framework and its test suites (its own git repo)
test_infra/            # Throwaway test stack: docker-compose.yml, docker_entry.sh, mariadb_init/, mssql_setup.sql
scripts/               # Bind-mounted to /app/scripts (the container's WORKDIR); configuration and user scripts
oracle_config/         # Bind-mounted to /app/oracle_config (TNS_ADMIN); tnsnames.ora, sqlnet.ora, wallets
```

### To use
1. Have [Docker Desktop](https://docs.docker.com/get-docker/desktop/) installed on your system
2. Clone the repo with the submodule (`git clone --recursive --remote-submodules https://github.com/joshurbain/vclods-docker.git`)
3. Place your files in the `scripts` folder
4. Build the instance and container (shown below)
5. Open a shell and use VCLODs directly (shown below)
6. Change the files in the scripts folder and it will change in your docker instance, as well


### Architecture support
The image builds natively on both `amd64` and `arm64` with the same toolset:
- Oracle Instant Client 23 + SQL*Plus (`sqlplus`)
- Microsoft SQL Server tools 18 (`sqlcmd`)

`full_build.sh` auto-detects the host architecture, or you can force one as shown below.


### Build the image and container
The _quick way_ builds from the `vclods/` working tree, starts the container and opens a shell:
```
./full_build.sh                # container "vclod", auto-detected arch, image tag vclods:1.0
./full_build.sh myname arm64   # container "vclod-myname" (not "myname"), forced arm64
```

Or by hand:
```
# Only applicable if you have a prior instance of the container
docker rm -f -v vclod

# In this directory, build the image
docker build --tag vclods:1.0 .

# Run the container
docker container run -i -t -d -v $(realpath ./scripts):/app/scripts --name vclod vclods:1.0

# or if you have a specific network to attach to the container
docker container run -i -t -d -v $(realpath ./scripts):/app/scripts --network=mariadb-network --name vclod vclods:1.0

# or if you want to use Oracle-specific networking (tnsnames.ora, sqlnet.ora, wallets; TNS_ADMIN points here)
docker container run -i -t -d -v $(realpath ./scripts):/app/scripts -v $(realpath ./oracle_config):/app/oracle_config --name vclod vclods:1.0
```

### Open a shell into the container
```
docker exec -it vclod /bin/bash
```

### Runtime configuration
Connection settings are passed as environment variables:
```
docker container run ... -e VCLOD_ENGINE=mssql -e VCLOD_HOST=my-sql-server -e VCLOD_USER=... -e VCLOD_PASSWORD=... -e VCLOD_DB=mydb --name vclod vclods:1.0
```

The entrypoint writes these into `/etc/vclods`, along with the fixed settings `VCLOD_USE_CGROUP=0`, `VCLOD_LOCK_DIR=/dev/shm/`, `VCLOD_ERR_DIR=/dev/shm/` and `LOG_BASE_DIR=/tmp/`. This only happens when the container command is the default `vclods`; with any other command `vclod` fails with "CONFIG_FILE must exist".


### Testing

This repo can be used to test the vclods framework in `vclods/`; starting a throwaway DBMS containers on a private network, running every suite and removing everything again:

```
./docker_run_tests.sh                                        # run all tests
./docker_run_tests.sh suites/smoke/vclod_dir/smoke_log.sh    # run one test (path relative to vclods/test/), prints its log
./docker_run_tests.sh --host-mode                            # run tests on a Linux host without Docker
./docker_run_tests.sh --all-engines                          # run including SQL Server and Oracle containers (slower)
./docker_run_tests.sh --strict-coverage                      # fail when coverage report lists anything untested
VCLODS_ARCH=amd64 MARIADB_TAG=mariadb:10.6 ./docker_run_tests.sh
```
Results are stored in `vclods/test/work/` and returns 0 when everything passed, 1 when anything failed and 2 when the stack could not start.


### Notes
- `sqlcmd` 18 encrypts connections and validates the server certificate by default. If your SQL Server uses a private CA, add the CA certificate to `/etc/pki/ca-trust/source/anchors/` in the image and run `update-ca-trust`.
- When using Oracle credentials, the `sqlnet.ora` file needs to be altered to state:
`WALLET_LOCATION = (SOURCE = (METHOD = file) (METHOD_DATA = (DIRECTORY="/app/oracle_config")))`


### Suggestions
Add a Docker network to share with this instance (as seen with `mariadb-network`). For example, to create a MariaDB database instance, you could use the following procedure:
```
# Pull down the image
docker pull mariadb:10.11

# Create the network
docker network create mariadb-network

# Run the container (feel free to change password accordingly)
docker run --name mariadb -p 127.0.0.1:3306:3306/tcp --network=mariadb-network -e MYSQL_ROOT_PASSWORD=r3@llyl4m3p@55w0rd -d mariadb:10.11 --max_allowed_packet=1073741824
# Or you can run the container without the local binding (more secure)
# docker run --name mariadb --network=mariadb-network -e MYSQL_ROOT_PASSWORD=r3@llyl4m3p@55w0rd -d mariadb:10.11 --max_allowed_packet=1073741824
```
(or use Docker Compose, as shown with the testing stack.)
