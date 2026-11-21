-- 102_sucursales_reales.sql
-- Carga las sucursales reales (mismo listado que fleefbplanta.sucursal, Fleet FB Planta).
-- Idempotente: INSERT IGNORE por fcCodigo (uk_sucursal_codigo); no modifica registros existentes.
-- Región: Fleet no la tiene; se asigna por ciudad (Norte por defecto). Revisar en Catálogos → Sucursales.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/102_sucursales_reales.sql

INSERT IGNORE INTO sucursal (fcCodigo, fcNombre, fcTipo, fiRegionId, fbActivo)
SELECT s.fcCodigo, s.fcNombre, 'SUCURSAL', r.fiId, 1
FROM (
  SELECT 'GUADALUPE' AS fcCodigo, 'Guadalupe' AS fcNombre, 'NORTE' AS fcRegion, 1 AS fiOrden UNION ALL
  SELECT 'PLANTA_CA5',       'Planta CA5',             'NORTE',  2 UNION ALL
  SELECT 'S105',             '105',                    'NORTE',  3 UNION ALL
  SELECT 'PLANTA_CMY',       'Planta CMY',             'NORTE',  4 UNION ALL
  SELECT 'TEGUCIGALPA',      'Tegucigalpa',            'CENTRO', 5 UNION ALL
  SELECT 'SALIDA_LA_LIMA',   'Salida a la Lima',       'NORTE',  6 UNION ALL
  SELECT 'SAN_LORENZO',      'San Lorenzo',            'SUR',    7 UNION ALL
  SELECT 'ACEROS_FARAJ',     'Aceros Faraj',           'NORTE',  8 UNION ALL
  SELECT 'PLANTA_SCY',       'Planta SCY',             'NORTE',  9 UNION ALL
  SELECT 'OMOA_CASA_PRES',   'Omoa casa presidencia',  'NORTE', 10 UNION ALL
  SELECT 'SPS_CASA_PRES',    'SPS casa presidencia',   'NORTE', 11
) s
JOIN region r ON r.fcCodigo = s.fcRegion
ORDER BY s.fiOrden;
