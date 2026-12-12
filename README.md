# Docker-based VCLODS (Variable Configuration Locking Operation Destination Scripts `ksh` Framework)
Building off [this great project](https://github.com/cstobey/vclods), we add [Docker](https://www.docker.com/get-started/) containerization to the project for quick development and security purposes.

### To use
1. Have Docker Desktop installed on your system
2. Clone the repo with the submodule (`git clone --recursive --remote-submodules https://github.com/joshurbain/vclods-docker.git`)
3. Place your files in the `scripts` folder
4. Build the instance and container (shown below)
5. Open a shell and use VCLODs directly (shown below)
6. Change the files in the scripts folder and it will change in your docker instance, as well


### Build an instance
```
# Only applicable if you have a prior instance of the container
docker rm -f -v vclod

# In this directory, run over the command line
docker build --tag vclods:1.0 .
```


### Build the container
```
docker container run -i -t -d -v $(realpath ./scripts):/app/scripts --name vclod vclods:1.0

# or if you have a specific network to attach to the container
docker container run -i -t -d -v $(realpath ./scripts):/app/scripts --network=mariadb-network --name vclod vclods:1.0

# or if you want to use Oracle-specific networking (tnsnames.ora, sqlnet.ora, wallets; TNS_ADMIN points here)
docker container run -i -t -d -v $(realpath ./scripts):/app/scripts -v $(realpath ./oracle_config):/app/oracle_config --name vclod vclods:1.0
```

### Architecture support
The image builds natively on both `amd64` and `arm64` with the same toolset:
- Oracle Instant Client 23 + SQL*Plus (`sqlplus`)
- Microsoft SQL Server tools 18 (`sqlcmd`)

`full_build.sh` auto-detects the host architecture, or you can force one: `./full_build.sh myname amd64`.

### Notes
- `sqlcmd` 18 encrypts connections and validates the server certificate by default. If your SQL Server uses a private CA, add the CA certificate to `/etc/pki/ca-trust/source/anchors/` in the image and run `update-ca-trust`.
- When using Oracle credentials, the `sqlnet.ora` file needs to be altered to state:
`WALLET_LOCATION = (SOURCE = (METHOD = file) (METHOD_DATA = (DIRECTORY="/app/oracle_config")))`


### Open a shell into the container
```
docker exec -it vclod /bin/bash
```


### Suggestions
1. Add a Docker network to share with this instance (as seen with `mariadb-network`). For example, to create a MariaDB database instance, you could use the following procedure:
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

2. Have aliases or scripts that automate the steps above (or just use the `full_build.sh` script 😉).
