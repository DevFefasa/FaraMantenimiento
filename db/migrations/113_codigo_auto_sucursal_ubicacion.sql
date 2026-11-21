-- 113: código automático al crear sucursal (lugar) y ubicación (petición 2026-11-17).
-- Si el código viene vacío al crear: sucursal = nombre en mayúsculas sin tildes (ej. SAN_LORENZO);
-- ubicación = <código sucursal>_<nombre> (ej. SPS_CASA_PRES_SALA). Si ya existe se agrega _2, _3...
-- Al editar el código sigue siendo obligatorio. Idempotente.

DROP FUNCTION IF EXISTS fn_codigo_desde_texto;
DELIMITER $$
CREATE FUNCTION fn_codigo_desde_texto(p_texto VARCHAR(250)) RETURNS VARCHAR(250)
DETERMINISTIC
BEGIN
  DECLARE v VARCHAR(250);
  SET v = UPPER(TRIM(IFNULL(p_texto, '')));
  SET v = REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(v, 'Á', 'A'), 'É', 'E'), 'Í', 'I'), 'Ó', 'O'), 'Ú', 'U');
  SET v = REPLACE(REPLACE(v, 'Ñ', 'N'), 'Ü', 'U');
  SET v = REGEXP_REPLACE(v, '[^A-Z0-9]+', '_');
  SET v = TRIM(BOTH '_' FROM v);
  RETURN v;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS sp_catalogo_sucursal_guardar;
DELIMITER $$
CREATE PROCEDURE sp_catalogo_sucursal_guardar(
  IN p_fiId INT,
  IN p_fcCodigo VARCHAR(30),
  IN p_fcNombre VARCHAR(150),
  IN p_fcTipo VARCHAR(20),
  IN p_fiRegionId INT,
  IN p_fcDireccion VARCHAR(250),
  IN p_fcTelefono VARCHAR(40),
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE v_tipo VARCHAR(20);
  DECLARE v_codigo VARCHAR(30);
  DECLARE v_base VARCHAR(30);
  DECLARE v_n INT DEFAULT 1;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el lugar' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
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
  IF v_tipo NOT IN ('SUCURSAL', 'AREA', 'DEPARTAMENTO') THEN
    SELECT 400 AS fiCodigo, 'El tipo debe ser SUCURSAL, AREA o DEPARTAMENTO' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  IF p_fiRegionId IS NULL OR p_fiRegionId <= 0 OR NOT EXISTS (SELECT 1 FROM region WHERE fiId = p_fiRegionId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La región no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  START TRANSACTION;
  IF p_fiId IS NULL OR p_fiId <= 0 THEN
    IF v_codigo = '' THEN
      SET v_base = LEFT(fn_codigo_desde_texto(p_fcNombre), 26);
      IF v_base = '' THEN SET v_base = 'LUGAR'; END IF;
      SET v_codigo = v_base;
      WHILE EXISTS (SELECT 1 FROM sucursal WHERE fcCodigo = v_codigo) DO
        SET v_n = v_n + 1;
        SET v_codigo = CONCAT(v_base, '_', v_n);
      END WHILE;
    ELSEIF EXISTS (SELECT 1 FROM sucursal WHERE fcCodigo = v_codigo) THEN
      ROLLBACK;
      SELECT 409 AS fiCodigo, 'Ya existe un lugar con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    INSERT INTO sucursal (fcCodigo, fcNombre, fcTipo, fiRegionId, fcDireccion, fcTelefono, fiCreadoPor, fbActivo)
    VALUES (v_codigo, TRIM(p_fcNombre), v_tipo, p_fiRegionId, NULLIF(TRIM(p_fcDireccion), ''), NULLIF(TRIM(p_fcTelefono), ''), p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID();
    COMMIT;
    SELECT 201 AS fiCodigo, 'Lugar creado correctamente' AS fcMensaje, 1 AS fbSucces,
           JSON_OBJECT('sucursal', v_id, 'codigo', v_codigo) AS fjData;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM sucursal WHERE fiId = p_fiId) THEN
      ROLLBACK;
      SELECT 404 AS fiCodigo, 'El lugar no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM sucursal WHERE fcCodigo = v_codigo AND fiId <> p_fiId) THEN
      ROLLBACK;
      SELECT 409 AS fiCodigo, 'Ya existe un lugar con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    UPDATE sucursal
    SET fcCodigo = v_codigo,
        fcNombre = TRIM(p_fcNombre),
        fcTipo = v_tipo,
        fiRegionId = p_fiRegionId,
        fcDireccion = NULLIF(TRIM(p_fcDireccion), ''),
        fcTelefono = NULLIF(TRIM(p_fcTelefono), ''),
        fdModificado = NOW(),
        fiModificadoPor = p_fiUsuarioId
    WHERE fiId = p_fiId;
    SET v_id = p_fiId;
    COMMIT;
    SELECT 200 AS fiCodigo, 'Lugar guardado correctamente' AS fcMensaje, 1 AS fbSucces,
           JSON_OBJECT('sucursal', v_id, 'codigo', v_codigo) AS fjData;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS sp_catalogo_ubicacion_guardar;
DELIMITER $$
CREATE PROCEDURE sp_catalogo_ubicacion_guardar(
  IN p_fiId INT,
  IN p_fcCodigo VARCHAR(30),
  IN p_fcNombre VARCHAR(150),
  IN p_fiSucursalId INT,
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
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar la ubicación' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SET v_codigo = TRIM(IFNULL(p_fcCodigo, ''));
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
    INSERT INTO ubicacion (fcCodigo, fcNombre, fiSucursalId, fiCreadoPor, fbActivo)
    VALUES (v_codigo, TRIM(p_fcNombre), p_fiSucursalId, p_fiUsuarioId, 1);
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
