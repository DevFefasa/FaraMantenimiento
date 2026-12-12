-- 164: lista propia de sucursales para Montacargas (pedido de Carlos Segura, 2026-12-11), con orden fijo.
--  * Tabla montacargassucursal: qué sucursales usa el módulo, en qué orden y si están activas para él.
--    Inactivas (Guadalupe, 105, Tegucigalpa): los registros y equipos viejos las conservan, pero no se escogen para nada nuevo.
--  * Sucursales nuevas solo de montacargas (San Pedro Sula, AFSA CA5/CMY/SCY, Otros): fbSoloMontacargas = 1,
--    así no aparecen en los combos de Mantenimiento (sp_catalogo_combos las excluye).
--  * sp_montacargas_sucursal_listar: la lista ordenada para las pantallas del módulo.
-- Idempotente. No borra ni mueve registros.
SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS montacargassucursal (
  fiSucursalId INT NOT NULL PRIMARY KEY,
  fiOrden INT NOT NULL DEFAULT 99,
  fbSoloMontacargas TINYINT(1) NOT NULL DEFAULT 0,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_montacargassucursal_sucursal FOREIGN KEY (fiSucursalId) REFERENCES sucursal (fiId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Sucursales nuevas (región igual a la planta correspondiente; SPS y Otros en Norte).
INSERT IGNORE INTO sucursal (fcCodigo, fcNombre, fcTipo, fiRegionId, fbActivo)
SELECT x.fcCodigo, x.fcNombre, 'SUCURSAL', COALESCE(s.fiRegionId, r.fiId), 1
FROM (
  SELECT 'SAN_PEDRO_SULA' AS fcCodigo, 'San Pedro Sula' AS fcNombre, NULL AS fcBase
  UNION ALL SELECT 'AFSA_CA5', 'AFSA CA5', 'PLANTA_CA5'
  UNION ALL SELECT 'AFSA_CMY', 'AFSA CMY', 'PLANTA_CMY'
  UNION ALL SELECT 'AFSA_SCY', 'AFSA SCY', 'PLANTA_SCY'
  UNION ALL SELECT 'MC_OTROS', 'Otros', NULL
) x
JOIN region r ON r.fcCodigo = 'NORTE'
LEFT JOIN sucursal s ON s.fcCodigo = x.fcBase COLLATE utf8mb4_unicode_ci;

-- Orden pedido: 1 SPS, 2 CA5, 3 SCY, 4 CMY, 5 SLO, 6 AFSA CA5, 7 AFSA CMY, 8 AFSA SCY, 9 Taller, 10 Otros.
INSERT IGNORE INTO montacargassucursal (fiSucursalId, fiOrden, fbSoloMontacargas, fbActivo)
SELECT s.fiId, x.fiOrden, x.fbSolo, x.fbActivo
FROM (
  SELECT 'SAN_PEDRO_SULA' AS fcCodigo, 1 AS fiOrden, 1 AS fbSolo, 1 AS fbActivo
  UNION ALL SELECT 'PLANTA_CA5', 2, 0, 1
  UNION ALL SELECT 'PLANTA_SCY', 3, 0, 1
  UNION ALL SELECT 'PLANTA_CMY', 4, 0, 1
  UNION ALL SELECT 'SAN_LORENZO', 5, 0, 1
  UNION ALL SELECT 'AFSA_CA5', 6, 1, 1
  UNION ALL SELECT 'AFSA_CMY', 7, 1, 1
  UNION ALL SELECT 'AFSA_SCY', 8, 1, 1
  UNION ALL SELECT 'TALLER_MONTACARGAS', 9, 0, 1
  UNION ALL SELECT 'MC_OTROS', 10, 1, 1
  UNION ALL SELECT 'GUADALUPE', 90, 0, 0
  UNION ALL SELECT 'S105', 91, 0, 0
  UNION ALL SELECT 'TEGUCIGALPA', 92, 0, 0
) x
JOIN sucursal s ON s.fcCodigo = x.fcCodigo COLLATE utf8mb4_unicode_ci;

DROP PROCEDURE IF EXISTS sp_montacargas_sucursal_listar;
DELIMITER $$
-- Sucursales del módulo en su orden. fbActivo = activa en el módulo y en el catálogo general.
CREATE PROCEDURE sp_montacargas_sucursal_listar()
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT s.fiId, s.fcCodigo, s.fcNombre, s.fiRegionId, ms.fiOrden,
         (ms.fbActivo = 1 AND s.fbActivo = 1) AS fbActivo
  FROM montacargassucursal ms
  JOIN sucursal s ON s.fiId = ms.fiSucursalId
  ORDER BY (ms.fbActivo = 1 AND s.fbActivo = 1) DESC, ms.fiOrden, s.fcNombre;
END$$
DELIMITER ;

-- sp_catalogo_combos (versión de 123) sin las sucursales que son solo de montacargas.
DROP PROCEDURE IF EXISTS sp_catalogo_combos;
DELIMITER $$
CREATE PROCEDURE sp_catalogo_combos()
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT r.fiId, r.fcCodigo, r.fcNombre FROM region r WHERE r.fbActivo = 1 ORDER BY r.fcNombre;
  SELECT s.fiId, s.fcCodigo, s.fcNombre, s.fcTipo, s.fiRegionId FROM sucursal s WHERE s.fbActivo = 1
    AND NOT EXISTS (SELECT 1 FROM montacargassucursal ms WHERE ms.fiSucursalId = s.fiId AND ms.fbSoloMontacargas = 1)
  ORDER BY s.fcNombre;
  SELECT u.fiId, u.fcCodigo, u.fcNombre, u.fiSucursalId, u.fiEdificioId FROM ubicacion u WHERE u.fbActivo = 1 ORDER BY u.fcNombre;
  SELECT a.fiId, a.fcCodigo, a.fcNombre, a.fiSucursalId, a.fiUbicacionId, a.fiCategoriaId FROM activo a WHERE a.fbActivo = 1 ORDER BY a.fcNombre;
  SELECT t.fiId, t.fcCodigo, t.fcNombre, t.fbRequiereAprobacion, t.fbEsPreventivo, t.fbEsPostFalla, t.fbRequiereFechaSugerida, t.fiOrden
  FROM tipomantenimiento t WHERE t.fbActivo = 1 ORDER BY t.fiOrden, t.fcNombre;
  SELECT c.fiId, c.fcCodigo, c.fcNombre, c.fiOrden FROM categoria c WHERE c.fbActivo = 1 ORDER BY c.fiOrden, c.fcNombre;
  SELECT p.fiId, p.fcCodigo, p.fcNombre, p.fiHorasRespuesta, p.fiHorasSolucion, p.fcColor, p.fiOrden FROM prioridad p WHERE p.fbActivo = 1 ORDER BY p.fiOrden, p.fcNombre;
  SELECT e.fiId, e.fcCodigo, e.fcNombre, e.fiOrden, e.fcColor, e.fbFinal FROM estado e WHERE e.fbActivo = 1 ORDER BY e.fiOrden, e.fcNombre;
  SELECT m.fiId, m.fcCodigo, m.fcNombre, m.fiOrden FROM motivoespera m WHERE m.fbActivo = 1 ORDER BY m.fiOrden, m.fcNombre;
  SELECT pr.fiId, pr.fcCodigo, pr.fcNombre, pr.fcEspecialidad FROM proveedor pr WHERE pr.fbActivo = 1 ORDER BY pr.fcNombre;
  SELECT te.fiId, te.fcCodigo, te.fcNombre, te.fiCategoriaId, te.fcTelefono FROM tecnico te WHERE te.fbActivo = 1 ORDER BY te.fcNombre;
  SELECT ar.fiId, ar.fcCodigo, ar.fcNombre FROM area ar WHERE ar.fbActivo = 1 ORDER BY ar.fcNombre;
  SELECT d.fiId, d.fcCodigo, d.fcNombre, d.fiAreaId FROM departamento d WHERE d.fbActivo = 1 ORDER BY d.fcNombre;
  SELECT tr.fiId, tr.fcCodigo, tr.fcNombre, tr.fcDescripcion AS fcTipo, tr.fiOrden FROM tiporesponsable tr WHERE tr.fbActivo = 1 ORDER BY tr.fiOrden, tr.fcNombre;
  SELECT um.fiId, um.fcCodigo, um.fcNombre, um.fiOrden FROM unidadmedida um WHERE um.fbActivo = 1 ORDER BY um.fiOrden, um.fcNombre;
  SELECT e.fiId, e.fcCodigo, e.fcNombre, e.fcTipo, e.fiSucursalId FROM edificio e WHERE e.fbActivo = 1 ORDER BY e.fcNombre;
  SELECT te.fiId, te.fcCodigo, te.fcNombre, te.fiOrden FROM tipoedificio te WHERE te.fbActivo = 1 ORDER BY te.fiOrden, te.fcNombre;
END$$
DELIMITER ;

CALL sp_migracion_registrar(164, '164_montacargas_sucursales');
