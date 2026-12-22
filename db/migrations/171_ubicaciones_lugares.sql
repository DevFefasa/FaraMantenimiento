-- 171_ubicaciones_lugares.sql (petición 2026-12-22)
-- Tras la mig 170 (Techo/Piso/... pasaron a "¿Qué tiene el problema?") los edificios Oficina y Bodega
-- quedaron solo con "Baños". Se agregan lugares reales por tipo de edificio:
--  * OFICINA y BODEGA: lista completa de lugares.
--  * TIENDA, FABRICA, APARTAMENTO: solo "Comedor" y "Pasillo" si les falta (acepta la variante en plural: "Pasillos").
-- Solo se inserta si el edificio no tiene ya una ubicación activa con ese nombre (o su plural/singular).
-- Código: <código edificio>_<sufijo> (máx. 30), sin chocar con uk_ubicacion_codigo.
--  * sp_catalogo_ubicacion_buscar_nombre: para el "+" de Ubicación en Tickets/Crear (solicitante sin Catálogos).
-- Idempotente.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/171_ubicaciones_lugares.sql

SET NAMES utf8mb4;

INSERT INTO ubicacion (fcCodigo, fcNombre, fiSucursalId, fiEdificioId, fbActivo)
SELECT x.fcCodigo, x.fcNombre, x.fiSucursalId, x.fiEdificioId, 1
FROM (
  SELECT CONCAT(LEFT(e.fcCodigo, 29 - CHAR_LENGTH(m.c)), '_', m.c) AS fcCodigo,
         m.n AS fcNombre, e.fiSucursalId, e.fiId AS fiEdificioId, m.o
  FROM edificio e
  JOIN (
    SELECT 'OFICINA' AS t, 'Oficina de contabilidad' AS n, 'CONTAB' AS c, 1 AS o
    UNION ALL SELECT 'OFICINA', 'Oficina de IT', 'IT', 2
    UNION ALL SELECT 'OFICINA', 'Oficina de recursos humanos', 'RRHH', 3
    UNION ALL SELECT 'OFICINA', 'Gerencia', 'GERENCIA', 4
    UNION ALL SELECT 'OFICINA', 'Recepción', 'RECEPCION', 5
    UNION ALL SELECT 'OFICINA', 'Sala de reuniones', 'SALA_REU', 6
    UNION ALL SELECT 'OFICINA', 'Comedor', 'COMEDOR', 7
    UNION ALL SELECT 'OFICINA', 'Cocina', 'COCINA', 8
    UNION ALL SELECT 'OFICINA', 'Pasillo', 'PASILLO', 9
    UNION ALL SELECT 'OFICINA', 'Segundo piso', 'PISO2', 10
    UNION ALL SELECT 'OFICINA', 'Archivo', 'ARCHIVO', 11
    UNION ALL SELECT 'OFICINA', 'Parqueo', 'PARQUEO', 12
    UNION ALL SELECT 'OFICINA', 'Baños', 'BANOS', 13
    UNION ALL SELECT 'BODEGA', 'Área de almacenamiento', 'ALMACEN', 1
    UNION ALL SELECT 'BODEGA', 'Andén / zona de carga', 'ANDEN', 2
    UNION ALL SELECT 'BODEGA', 'Oficina de bodega', 'OF_BODEGA', 3
    UNION ALL SELECT 'BODEGA', 'Comedor', 'COMEDOR', 4
    UNION ALL SELECT 'BODEGA', 'Pasillo', 'PASILLO', 5
    UNION ALL SELECT 'BODEGA', 'Patio', 'PATIO', 6
    UNION ALL SELECT 'BODEGA', 'Parqueo', 'PARQUEO', 7
    UNION ALL SELECT 'BODEGA', 'Caseta de seguridad', 'CASETA', 8
    UNION ALL SELECT 'BODEGA', 'Baños', 'BANOS', 9
    UNION ALL SELECT 'TIENDA', 'Comedor', 'COMEDOR', 1
    UNION ALL SELECT 'TIENDA', 'Pasillo', 'PASILLO', 2
    UNION ALL SELECT 'FABRICA', 'Comedor', 'COMEDOR', 1
    UNION ALL SELECT 'FABRICA', 'Pasillo', 'PASILLO', 2
    UNION ALL SELECT 'APARTAMENTO', 'Comedor', 'COMEDOR', 1
    UNION ALL SELECT 'APARTAMENTO', 'Pasillo', 'PASILLO', 2
  ) m ON m.t = e.fcTipo
  WHERE e.fbActivo = 1
    AND NOT EXISTS (
      SELECT 1 FROM ubicacion u
      WHERE u.fiEdificioId = e.fiId AND u.fbActivo = 1
        AND (u.fcNombre = m.n OR u.fcNombre = CONCAT(m.n, 's') OR CONCAT(u.fcNombre, 's') = m.n)
    )
) x
WHERE NOT EXISTS (SELECT 1 FROM ubicacion u2 WHERE u2.fcCodigo = x.fcCodigo)
ORDER BY x.fiEdificioId, x.o;

DROP PROCEDURE IF EXISTS sp_catalogo_ubicacion_buscar_nombre;

DELIMITER $$
-- Ubicación activa con ese nombre (sin distinguir mayúsculas/acentos) en la sucursal y edificio dados.
CREATE PROCEDURE sp_catalogo_ubicacion_buscar_nombre(IN p_fiSucursalId INT, IN p_fiEdificioId INT, IN p_fcNombre VARCHAR(150))
BEGIN
  DECLARE v_edif INT;
  SET v_edif = IF(p_fiEdificioId IS NULL OR p_fiEdificioId <= 0, NULL, p_fiEdificioId);
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT u.fiId, u.fcCodigo, u.fcNombre, u.fiSucursalId, u.fiEdificioId, u.fbActivo
  FROM ubicacion u
  WHERE u.fiSucursalId = p_fiSucursalId
    AND u.fiEdificioId <=> v_edif
    AND u.fbActivo = 1
    AND u.fcNombre = TRIM(IFNULL(p_fcNombre, ''))
  ORDER BY u.fiId
  LIMIT 1;
END$$
DELIMITER ;

CALL sp_migracion_registrar(171, '171_ubicaciones_lugares');
