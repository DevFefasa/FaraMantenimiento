-- 103_ubicaciones_bodegas.sql
-- Ubicaciones reales: las bodegas de Fleet FB Planta (fleefbplanta.bodega) en su sucursal.
-- Además corrige la región de Planta CMY (Comayagua → Centro).
-- Idempotente: INSERT IGNORE por fcCodigo; el UPDATE deja el mismo valor si se repite.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/103_ubicaciones_bodegas.sql

INSERT IGNORE INTO ubicacion (fcCodigo, fcNombre, fiSucursalId, fbActivo)
SELECT b.fcCodigo, b.fcNombre, s.fiId, 1
FROM (
  SELECT 'W3000' AS fcCodigo, 'Bodega Planta CA5 (W3000)' AS fcNombre, 'PLANTA_CA5' AS fcSucursal UNION ALL
  SELECT 'W3001', 'Bodega Planta Comayagua (W3001)', 'PLANTA_CMY' UNION ALL
  SELECT 'W3002', 'Bodega Planta Santa Cruz (W3002)', 'PLANTA_SCY'
) b
JOIN sucursal s ON s.fcCodigo = b.fcSucursal;

UPDATE sucursal s
JOIN region r ON r.fcCodigo = 'CENTRO'
SET s.fiRegionId = r.fiId
WHERE s.fcCodigo = 'PLANTA_CMY';
