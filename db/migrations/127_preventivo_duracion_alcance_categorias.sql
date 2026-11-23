-- 127: duración de visita ocupa días seguidos (sin traslape activo/técnico);
--      desactivar categorías/activos fuera de alcance de Mantenimiento;
--      pantallas Montacargas ya se asignan por rolpermiso (sin hardcode de rol en app).
-- Idempotente. NO toca tickets/detalle ni catálogos de motivos/categoría contable.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/127_preventivo_duracion_alcance_categorias.sql

SET NAMES utf8mb4;

-- ---------------------------------------------------------------------------
-- (a) Categorías / activos fuera de alcance de Mantenimiento (desactivar, no borrar)
-- ---------------------------------------------------------------------------
-- Existentes: generadores/plantas, montacargas/equipo carga, racks/estanterías.
UPDATE categoria
SET fbActivo = 0, fdModificado = NOW()
WHERE fcCodigo IN ('PLANTAS_ELECTRICAS', 'MONTACARGAS', 'ESTRUCTURAS')
  AND fbActivo = 1;

-- Catálogos pedidos que aún no existían: quedan inactivos para no aparecer en combos.
INSERT INTO categoria (fcCodigo, fcNombre, fiOrden, fbActivo, fdCreado)
SELECT v.fcCodigo, v.fcNombre, v.fiOrden, 0, NOW()
FROM (
  SELECT 'MOBILIARIO' AS fcCodigo, 'Mobiliario' AS fcNombre, 90 AS fiOrden
  UNION ALL SELECT 'EQUIPO_OFICINA', 'Equipo de oficina', 91
  UNION ALL SELECT 'EQUIPO_PESADO', 'Equipo pesado', 92
) v
WHERE NOT EXISTS (SELECT 1 FROM categoria c WHERE c.fcCodigo = v.fcCodigo);

UPDATE categoria
SET fbActivo = 0, fdModificado = NOW()
WHERE fcCodigo IN ('MOBILIARIO', 'EQUIPO_OFICINA', 'EQUIPO_PESADO')
  AND fbActivo = 1;

-- Activos de esas categorías (y por nombre/código si quedaron mal clasificados).
UPDATE activo a
LEFT JOIN categoria c ON c.fiId = a.fiCategoriaId
SET a.fbActivo = 0, a.fdModificado = NOW()
WHERE a.fbActivo = 1
  AND (
    c.fcCodigo IN ('PLANTAS_ELECTRICAS', 'MONTACARGAS', 'ESTRUCTURAS', 'MOBILIARIO', 'EQUIPO_OFICINA', 'EQUIPO_PESADO')
    OR LOWER(IFNULL(a.fcNombre, '')) REGEXP 'generador|montacargas|equipo pesado|mobiliario|equipo de oficina|^rack|racks de|estanter'
    OR LOWER(IFNULL(a.fcCodigo, '')) REGEXP '(^|-)(pe|mont|rack)(-|$)'
  );

-- ---------------------------------------------------------------------------
-- Duración: sp_preventivo_fechas_ocupadas expande cada visita a N días seguidos
-- ---------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_preventivo_fechas_ocupadas;

DELIMITER $$

CREATE PROCEDURE sp_preventivo_fechas_ocupadas(IN p_fiAnio INT, IN p_fiSucursalId INT)
proc: BEGIN
  IF p_fiAnio IS NULL OR p_fiAnio < 2000 THEN
    SELECT 400 AS fiCodigo, 'El año no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('anio', p_fiAnio) AS fjData;
  -- Una fila por día ocupado de la visita (inicio + fiDuracionDias-1).
  SELECT
    DATE_ADD(e.fdFechaProgramada, INTERVAL seq.n DAY) AS fdFecha,
    GREATEST(IFNULL(p.fiDuracionDias, 1), 1) AS fiDuracionDias,
    p.fiActivoId,
    p.fiTecnicoId,
    p.fiId AS fiPlanId,
    p.fcNombre
  FROM planpreventivoejecucion e
  JOIN planpreventivo p ON p.fiId = e.fiPlanId
  JOIN (
    SELECT 0 AS n UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
    UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9
    UNION ALL SELECT 10 UNION ALL SELECT 11 UNION ALL SELECT 12 UNION ALL SELECT 13 UNION ALL SELECT 14
    UNION ALL SELECT 15 UNION ALL SELECT 16 UNION ALL SELECT 17 UNION ALL SELECT 18 UNION ALL SELECT 19
    UNION ALL SELECT 20 UNION ALL SELECT 21 UNION ALL SELECT 22 UNION ALL SELECT 23 UNION ALL SELECT 24
    UNION ALL SELECT 25 UNION ALL SELECT 26 UNION ALL SELECT 27 UNION ALL SELECT 28 UNION ALL SELECT 29
  ) seq ON seq.n < GREATEST(IFNULL(p.fiDuracionDias, 1), 1)
  WHERE p.fbActivo = 1
    AND YEAR(e.fdFechaProgramada) = p_fiAnio
    AND (p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR p.fiSucursalId = p_fiSucursalId)
  ORDER BY fdFecha, p.fiId;
END$$

DELIMITER ;
