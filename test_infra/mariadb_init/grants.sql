-- log2sql and .etl switch binlog settings for their session (MariaDB 10.5+; older versions need SUPER instead)
GRANT BINLOG ADMIN ON *.* TO 'vclods_test'@'%';
