-- 105_usuario_fk_sucursal.sql
-- usuario.fiSucursalId no tenía llave foránea a sucursal (la tabla usuario se creó antes que sucursal).
-- Idempotente: crea índice y FK solo si no existen.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/105_usuario_fk_sucursal.sql

SET @ix := (SELECT COUNT(*) FROM information_schema.STATISTICS
            WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'usuario' AND COLUMN_NAME = 'fiSucursalId');
SET @sql := IF(@ix = 0, 'ALTER TABLE usuario ADD KEY ix_usuario_sucursal (fiSucursalId)', 'SELECT 1');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

SET @fk := (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE
            WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'usuario' AND COLUMN_NAME = 'fiSucursalId'
              AND REFERENCED_TABLE_NAME = 'sucursal');
SET @sql := IF(@fk = 0,
  'ALTER TABLE usuario ADD CONSTRAINT fk_usuario_sucursal FOREIGN KEY (fiSucursalId) REFERENCES sucursal (fiId)',
  'SELECT 1');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;
