-- 168: código automático en Áreas y Departamentos (petición 2026-12-14).
-- Si el código viene vacío: al crear se genera desde el nombre (usa fn_codigo_desde_texto de la 113, con _2, _3... si ya existe);
-- al editar se conserva el código actual. Idempotente.
SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_catalogo_area_guardar;
DROP PROCEDURE IF EXISTS sp_catalogo_departamento_guardar;

DELIMITER $$

CREATE PROCEDURE sp_catalogo_area_guardar(
  IN p_fiId INT,
  IN p_fcCodigo VARCHAR(30),
  IN p_fcNombre VARCHAR(100),
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE v_codigo VARCHAR(30);
  DECLARE v_base VARCHAR(30);
  DECLARE v_n INT DEFAULT 1;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el área' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF TRIM(IFNULL(p_fcNombre, '')) = '' THEN
    SELECT 400 AS fiCodigo, 'El nombre es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  SET v_codigo = TRIM(IFNULL(p_fcCodigo, ''));
  START TRANSACTION;
  -- Código vacío: al editar se conserva el actual; al crear se genera desde el nombre (ej. RECURSOS_HUMANOS, _2 si ya existe).
  IF v_codigo = '' AND p_fiId IS NOT NULL AND p_fiId > 0 THEN
    SELECT fcCodigo INTO v_codigo FROM area WHERE fiId = p_fiId;
    SET v_codigo = IFNULL(v_codigo, '');
  END IF;
  IF v_codigo = '' THEN
    SET v_base = LEFT(fn_codigo_desde_texto(p_fcNombre), 26);
    IF v_base = '' THEN SET v_base = 'AREA'; END IF;
    SET v_codigo = v_base;
    WHILE EXISTS (SELECT 1 FROM area WHERE fcCodigo = v_codigo AND fiId <> IFNULL(p_fiId, 0)) DO
      SET v_n = v_n + 1;
      SET v_codigo = CONCAT(v_base, '_', v_n);
    END WHILE;
  END IF;
  IF p_fiId IS NULL OR p_fiId <= 0 THEN
    IF EXISTS (SELECT 1 FROM area WHERE fcCodigo = v_codigo) THEN
      ROLLBACK;
      SELECT 409 AS fiCodigo, 'Ya existe un área con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    INSERT INTO area (fcCodigo, fcNombre, fiCreadoPor, fbActivo)
    VALUES (v_codigo, TRIM(p_fcNombre), p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID();
    COMMIT;
    SELECT 201 AS fiCodigo, 'Área creada correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('area', v_id) AS fjData;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM area WHERE fiId = p_fiId) THEN
      ROLLBACK;
      SELECT 404 AS fiCodigo, 'El área no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM area WHERE fcCodigo = v_codigo AND fiId <> p_fiId) THEN
      ROLLBACK;
      SELECT 409 AS fiCodigo, 'Ya existe un área con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    UPDATE area
    SET fcCodigo = v_codigo,
        fcNombre = TRIM(p_fcNombre),
        fdModificado = NOW(),
        fiModificadoPor = p_fiUsuarioId
    WHERE fiId = p_fiId;
    SET v_id = p_fiId;
    COMMIT;
    SELECT 200 AS fiCodigo, 'Área guardada correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('area', v_id) AS fjData;
  END IF;
END$$

CREATE PROCEDURE sp_catalogo_departamento_guardar(
  IN p_fiId INT,
  IN p_fcCodigo VARCHAR(30),
  IN p_fcNombre VARCHAR(100),
  IN p_fiAreaId INT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE v_codigo VARCHAR(30);
  DECLARE v_base VARCHAR(30);
  DECLARE v_n INT DEFAULT 1;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el departamento' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF TRIM(IFNULL(p_fcNombre, '')) = '' THEN
    SELECT 400 AS fiCodigo, 'El nombre es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  IF p_fiAreaId IS NULL OR p_fiAreaId <= 0 OR NOT EXISTS (SELECT 1 FROM area WHERE fiId = p_fiAreaId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'El área no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  SET v_codigo = TRIM(IFNULL(p_fcCodigo, ''));
  START TRANSACTION;
  -- Código vacío: al editar se conserva el actual; al crear se genera desde el nombre (ej. RECURSOS_HUMANOS, _2 si ya existe).
  IF v_codigo = '' AND p_fiId IS NOT NULL AND p_fiId > 0 THEN
    SELECT fcCodigo INTO v_codigo FROM departamento WHERE fiId = p_fiId;
    SET v_codigo = IFNULL(v_codigo, '');
  END IF;
  IF v_codigo = '' THEN
    SET v_base = LEFT(fn_codigo_desde_texto(p_fcNombre), 26);
    IF v_base = '' THEN SET v_base = 'DEPARTAMENTO'; END IF;
    SET v_codigo = v_base;
    WHILE EXISTS (SELECT 1 FROM departamento WHERE fcCodigo = v_codigo AND fiId <> IFNULL(p_fiId, 0)) DO
      SET v_n = v_n + 1;
      SET v_codigo = CONCAT(v_base, '_', v_n);
    END WHILE;
  END IF;
  IF p_fiId IS NULL OR p_fiId <= 0 THEN
    IF EXISTS (SELECT 1 FROM departamento WHERE fcCodigo = v_codigo) THEN
      ROLLBACK;
      SELECT 409 AS fiCodigo, 'Ya existe un departamento con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    INSERT INTO departamento (fcCodigo, fcNombre, fiAreaId, fiCreadoPor, fbActivo)
    VALUES (v_codigo, TRIM(p_fcNombre), p_fiAreaId, p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID();
    COMMIT;
    SELECT 201 AS fiCodigo, 'Departamento creado correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('departamento', v_id) AS fjData;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM departamento WHERE fiId = p_fiId) THEN
      ROLLBACK;
      SELECT 404 AS fiCodigo, 'El departamento no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM departamento WHERE fcCodigo = v_codigo AND fiId <> p_fiId) THEN
      ROLLBACK;
      SELECT 409 AS fiCodigo, 'Ya existe un departamento con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    UPDATE departamento
    SET fcCodigo = v_codigo,
        fcNombre = TRIM(p_fcNombre),
        fiAreaId = p_fiAreaId,
        fdModificado = NOW(),
        fiModificadoPor = p_fiUsuarioId
    WHERE fiId = p_fiId;
    SET v_id = p_fiId;
    COMMIT;
    SELECT 200 AS fiCodigo, 'Departamento guardado correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('departamento', v_id) AS fjData;
  END IF;
END$$

DELIMITER ;

CALL sp_migracion_registrar(168, '168_area_departamento_codigo_auto');
