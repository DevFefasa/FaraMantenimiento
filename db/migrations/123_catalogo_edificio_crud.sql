-- 123_catalogo_edificio_crud.sql
-- CRUD de edificios en Catálogos + tipoedificio (tabla) + ubicacion.fiEdificioId en SPs.
-- Callers: CatalogoRepositorio / CatalogosController tipo=edificios|ubicaciones.
-- Idempotente. No toca sp_ticket_obtener ni niveles de presupuesto.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/123_catalogo_edificio_crud.sql

SET NAMES utf8mb4;

-- ---------------------------------------------------------------------------
-- 1) Catálogo de tipos de edificio (referencia fija)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS tipoedificio (
  fiId INT NOT NULL AUTO_INCREMENT,
  fcCodigo VARCHAR(20) NOT NULL,
  fcNombre VARCHAR(60) NOT NULL,
  fiOrden INT NOT NULL DEFAULT 0,
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_tipoedificio_codigo (fcCodigo),
  KEY ix_tipoedificio_orden (fiOrden)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT IGNORE INTO tipoedificio (fcCodigo, fcNombre, fiOrden) VALUES
  ('TIENDA', 'Tienda', 1),
  ('BODEGA', 'Bodega', 2),
  ('OFICINA', 'Oficina', 3),
  ('FABRICA', 'Fábrica', 4),
  ('APARTAMENTO', 'Apartamento', 5);

-- ---------------------------------------------------------------------------
-- 2) SPs edificio
-- ---------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_catalogo_edificio_listar;
DROP PROCEDURE IF EXISTS sp_catalogo_edificio_obtener;
DROP PROCEDURE IF EXISTS sp_catalogo_edificio_guardar;
DROP PROCEDURE IF EXISTS sp_catalogo_edificio_activar;

DELIMITER $$

CREATE PROCEDURE sp_catalogo_edificio_listar(IN p_fbSoloActivos TINYINT, IN p_fiSucursalId INT)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT e.fiId, e.fcCodigo, e.fcNombre, e.fcTipo, te.fcNombre AS fcTipoNombre,
         e.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         e.fbActivo, e.fdCreado, e.fdModificado
  FROM edificio e
  INNER JOIN sucursal s ON s.fiId = e.fiSucursalId
  LEFT JOIN tipoedificio te ON te.fcCodigo = e.fcTipo
  WHERE (IFNULL(p_fbSoloActivos, 1) = 0 OR e.fbActivo = 1)
    AND (p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR e.fiSucursalId = p_fiSucursalId)
  ORDER BY s.fcNombre, e.fcNombre;
END$$

CREATE PROCEDURE sp_catalogo_edificio_obtener(IN p_fiId INT)
proc: BEGIN
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM edificio WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El edificio no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('edificio', p_fiId) AS fjData;
  SELECT e.fiId, e.fcCodigo, e.fcNombre, e.fcTipo, te.fcNombre AS fcTipoNombre,
         e.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         e.fbActivo, e.fdCreado, e.fiCreadoPor, e.fdModificado, e.fiModificadoPor
  FROM edificio e
  INNER JOIN sucursal s ON s.fiId = e.fiSucursalId
  LEFT JOIN tipoedificio te ON te.fcCodigo = e.fcTipo
  WHERE e.fiId = p_fiId;
END$$

CREATE PROCEDURE sp_catalogo_edificio_guardar(
  IN p_fiId INT,
  IN p_fcCodigo VARCHAR(40),
  IN p_fcNombre VARCHAR(150),
  IN p_fcTipo VARCHAR(20),
  IN p_fiSucursalId INT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE v_codigo VARCHAR(40);
  DECLARE v_base VARCHAR(40);
  DECLARE v_tipo VARCHAR(20);
  DECLARE v_n INT DEFAULT 1;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el edificio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SET v_tipo = UPPER(TRIM(IFNULL(p_fcTipo, '')));
  SET v_codigo = TRIM(IFNULL(p_fcCodigo, ''));

  IF v_codigo = '' AND p_fiId IS NOT NULL AND p_fiId > 0 THEN
    SELECT 400 AS fiCodigo, 'El código es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  IF TRIM(IFNULL(p_fcNombre, '')) = '' THEN
    SELECT 400 AS fiCodigo, 'El nombre es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  IF v_tipo = '' OR NOT EXISTS (SELECT 1 FROM tipoedificio WHERE fcCodigo = v_tipo AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'El tipo de edificio no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  IF p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR NOT EXISTS (SELECT 1 FROM sucursal WHERE fiId = p_fiSucursalId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La sucursal no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  START TRANSACTION;
  IF p_fiId IS NULL OR p_fiId <= 0 THEN
    IF v_codigo = '' THEN
      SET v_base = LEFT(TRIM(BOTH '_' FROM CONCAT(
                     (SELECT fcCodigo FROM sucursal WHERE fiId = p_fiSucursalId), '_', v_tipo)), 36);
      SET v_codigo = v_base;
      WHILE EXISTS (SELECT 1 FROM edificio WHERE fcCodigo = v_codigo) DO
        SET v_n = v_n + 1;
        SET v_codigo = CONCAT(v_base, '_', v_n);
      END WHILE;
    ELSEIF EXISTS (SELECT 1 FROM edificio WHERE fcCodigo = v_codigo) THEN
      ROLLBACK;
      SELECT 409 AS fiCodigo, 'Ya existe un edificio con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    INSERT INTO edificio (fcCodigo, fcNombre, fcTipo, fiSucursalId, fiCreadoPor, fbActivo)
    VALUES (v_codigo, TRIM(p_fcNombre), v_tipo, p_fiSucursalId, p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID();
    COMMIT;
    SELECT 201 AS fiCodigo, 'Edificio creado correctamente' AS fcMensaje, 1 AS fbSucces,
           JSON_OBJECT('edificio', v_id, 'codigo', v_codigo) AS fjData;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM edificio WHERE fiId = p_fiId) THEN
      ROLLBACK;
      SELECT 404 AS fiCodigo, 'El edificio no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM edificio WHERE fcCodigo = v_codigo AND fiId <> p_fiId) THEN
      ROLLBACK;
      SELECT 409 AS fiCodigo, 'Ya existe un edificio con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    UPDATE edificio
    SET fcCodigo = v_codigo,
        fcNombre = TRIM(p_fcNombre),
        fcTipo = v_tipo,
        fiSucursalId = p_fiSucursalId,
        fdModificado = NOW(),
        fiModificadoPor = p_fiUsuarioId
    WHERE fiId = p_fiId;
    SET v_id = p_fiId;
    COMMIT;
    SELECT 200 AS fiCodigo, 'Edificio guardado correctamente' AS fcMensaje, 1 AS fbSucces,
           JSON_OBJECT('edificio', v_id, 'codigo', v_codigo) AS fjData;
  END IF;
END$$

CREATE PROCEDURE sp_catalogo_edificio_activar(
  IN p_fiId INT,
  IN p_fbActivo TINYINT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al actualizar el edificio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM edificio WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El edificio no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  START TRANSACTION;
  UPDATE edificio
  SET fbActivo = IF(IFNULL(p_fbActivo, 0) = 1, 1, 0),
      fdModificado = NOW(),
      fiModificadoPor = p_fiUsuarioId
  WHERE fiId = p_fiId;
  COMMIT;
  SELECT 200 AS fiCodigo,
         IF(IFNULL(p_fbActivo, 0) = 1, 'Edificio activado correctamente', 'Edificio desactivado correctamente') AS fcMensaje,
         1 AS fbSucces, JSON_OBJECT('edificio', p_fiId) AS fjData;
END$$

DELIMITER ;

-- ---------------------------------------------------------------------------
-- 3) Ubicación: listar/obtener/guardar con fiEdificioId
-- ---------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_catalogo_ubicacion_listar;
DROP PROCEDURE IF EXISTS sp_catalogo_ubicacion_obtener;
DROP PROCEDURE IF EXISTS sp_catalogo_ubicacion_guardar;

DELIMITER $$

CREATE PROCEDURE sp_catalogo_ubicacion_listar(IN p_fbSoloActivos TINYINT, IN p_fiSucursalId INT)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT u.fiId, u.fcCodigo, u.fcNombre, u.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         u.fiEdificioId, e.fcNombre AS fcEdificioNombre,
         u.fbActivo, u.fdCreado, u.fdModificado
  FROM ubicacion u
  INNER JOIN sucursal s ON s.fiId = u.fiSucursalId
  LEFT JOIN edificio e ON e.fiId = u.fiEdificioId
  WHERE (IFNULL(p_fbSoloActivos, 1) = 0 OR u.fbActivo = 1)
    AND (p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR u.fiSucursalId = p_fiSucursalId)
  ORDER BY u.fcNombre;
END$$

CREATE PROCEDURE sp_catalogo_ubicacion_obtener(IN p_fiId INT)
proc: BEGIN
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM ubicacion WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'La ubicación no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('ubicacion', p_fiId) AS fjData;
  SELECT u.fiId, u.fcCodigo, u.fcNombre, u.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         u.fiEdificioId, e.fcNombre AS fcEdificioNombre,
         u.fbActivo, u.fdCreado, u.fiCreadoPor, u.fdModificado, u.fiModificadoPor
  FROM ubicacion u
  INNER JOIN sucursal s ON s.fiId = u.fiSucursalId
  LEFT JOIN edificio e ON e.fiId = u.fiEdificioId
  WHERE u.fiId = p_fiId;
END$$

CREATE PROCEDURE sp_catalogo_ubicacion_guardar(
  IN p_fiId INT,
  IN p_fcCodigo VARCHAR(30),
  IN p_fcNombre VARCHAR(150),
  IN p_fiSucursalId INT,
  IN p_fiEdificioId INT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE v_codigo VARCHAR(30);
  DECLARE v_base VARCHAR(30);
  DECLARE v_edif INT;
  DECLARE v_n INT DEFAULT 1;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar la ubicación' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SET v_codigo = TRIM(IFNULL(p_fcCodigo, ''));
  SET v_edif = IF(p_fiEdificioId IS NULL OR p_fiEdificioId <= 0, NULL, p_fiEdificioId);

  IF v_codigo = '' AND p_fiId IS NOT NULL AND p_fiId > 0 THEN
    SELECT 400 AS fiCodigo, 'El código es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  IF TRIM(IFNULL(p_fcNombre, '')) = '' THEN
    SELECT 400 AS fiCodigo, 'El nombre es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  IF p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR NOT EXISTS (SELECT 1 FROM sucursal WHERE fiId = p_fiSucursalId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La sucursal no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  IF v_edif IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM edificio WHERE fiId = v_edif AND fiSucursalId = p_fiSucursalId AND fbActivo = 1
  ) THEN
    SELECT 400 AS fiCodigo, 'El edificio no es válido para la sucursal' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  START TRANSACTION;
  IF p_fiId IS NULL OR p_fiId <= 0 THEN
    IF v_codigo = '' THEN
      SET v_base = LEFT(TRIM(BOTH '_' FROM CONCAT(
                     (SELECT fcCodigo FROM sucursal WHERE fiId = p_fiSucursalId), '_',
                     fn_codigo_desde_texto(p_fcNombre))), 26);
      SET v_codigo = v_base;
      WHILE EXISTS (SELECT 1 FROM ubicacion WHERE fcCodigo = v_codigo) DO
        SET v_n = v_n + 1;
        SET v_codigo = CONCAT(v_base, '_', v_n);
      END WHILE;
    ELSEIF EXISTS (SELECT 1 FROM ubicacion WHERE fcCodigo = v_codigo) THEN
      ROLLBACK;
      SELECT 409 AS fiCodigo, 'Ya existe una ubicación con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    INSERT INTO ubicacion (fcCodigo, fcNombre, fiSucursalId, fiEdificioId, fiCreadoPor, fbActivo)
    VALUES (v_codigo, TRIM(p_fcNombre), p_fiSucursalId, v_edif, p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID();
    COMMIT;
    SELECT 201 AS fiCodigo, 'Ubicación creada correctamente' AS fcMensaje, 1 AS fbSucces,
           JSON_OBJECT('ubicacion', v_id, 'codigo', v_codigo) AS fjData;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM ubicacion WHERE fiId = p_fiId) THEN
      ROLLBACK;
      SELECT 404 AS fiCodigo, 'La ubicación no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM ubicacion WHERE fcCodigo = v_codigo AND fiId <> p_fiId) THEN
      ROLLBACK;
      SELECT 409 AS fiCodigo, 'Ya existe una ubicación con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    UPDATE ubicacion
    SET fcCodigo = v_codigo,
        fcNombre = TRIM(p_fcNombre),
        fiSucursalId = p_fiSucursalId,
        fiEdificioId = v_edif,
        fdModificado = NOW(),
        fiModificadoPor = p_fiUsuarioId
    WHERE fiId = p_fiId;
    SET v_id = p_fiId;
    COMMIT;
    SELECT 200 AS fiCodigo, 'Ubicación guardada correctamente' AS fcMensaje, 1 AS fbSucces,
           JSON_OBJECT('ubicacion', v_id, 'codigo', v_codigo) AS fjData;
  END IF;
END$$

DELIMITER ;

-- ---------------------------------------------------------------------------
-- 4) Combos: tipos de edificio al final
-- ---------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_catalogo_combos;
DELIMITER $$
CREATE PROCEDURE sp_catalogo_combos()
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT r.fiId, r.fcCodigo, r.fcNombre FROM region r WHERE r.fbActivo = 1 ORDER BY r.fcNombre;
  SELECT s.fiId, s.fcCodigo, s.fcNombre, s.fcTipo, s.fiRegionId FROM sucursal s WHERE s.fbActivo = 1 ORDER BY s.fcNombre;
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
