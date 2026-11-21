-- 110_activo_inventario_codigo_auto.sql
-- Reunión 2026-11-16: activos con "Inventario" (número de inventario/placa) y código automático.
-- Código vacío al crear → <código sucursal>-<NNN> (siguiente libre). Al editar, el código no puede quedar vacío.
-- Callers: CatalogoRepositorio.Activo*. Idempotente.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/110_activo_inventario_codigo_auto.sql

SET NAMES utf8mb4;

SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS
           WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'activo' AND COLUMN_NAME = 'fcInventario');
SET @s := IF(@c = 0, 'ALTER TABLE activo ADD COLUMN fcInventario VARCHAR(50) NULL AFTER fcSerie, ADD KEY ix_activo_inventario (fcInventario)', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

DROP PROCEDURE IF EXISTS sp_catalogo_activo_listar;
DROP PROCEDURE IF EXISTS sp_catalogo_activo_obtener;
DROP PROCEDURE IF EXISTS sp_catalogo_activo_guardar;

DELIMITER $$
CREATE PROCEDURE sp_catalogo_activo_listar(IN p_fbSoloActivos TINYINT, IN p_fiSucursalId INT, IN p_fiCategoriaId INT)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT a.fiId, a.fcCodigo, a.fcNombre, a.fcMarca, a.fcModelo, a.fcSerie, a.fcInventario,
         a.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         a.fiUbicacionId, u.fcNombre AS fcUbicacionNombre,
         a.fiCategoriaId, c.fcNombre AS fcCategoriaNombre,
         a.fdFechaInstalacion, a.fbActivo, a.fdCreado, a.fdModificado
  FROM activo a
  INNER JOIN sucursal s ON s.fiId = a.fiSucursalId
  LEFT JOIN ubicacion u ON u.fiId = a.fiUbicacionId
  LEFT JOIN categoria c ON c.fiId = a.fiCategoriaId
  WHERE (IFNULL(p_fbSoloActivos, 1) = 0 OR a.fbActivo = 1)
    AND (p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR a.fiSucursalId = p_fiSucursalId)
    AND (p_fiCategoriaId IS NULL OR p_fiCategoriaId <= 0 OR a.fiCategoriaId = p_fiCategoriaId)
  ORDER BY a.fcNombre;
END$$

CREATE PROCEDURE sp_catalogo_activo_obtener(IN p_fiId INT)
proc: BEGIN
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM activo WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El activo no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('activo', p_fiId) AS fjData;
  SELECT a.fiId, a.fcCodigo, a.fcNombre, a.fcMarca, a.fcModelo, a.fcSerie, a.fcInventario,
         a.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         a.fiUbicacionId, u.fcNombre AS fcUbicacionNombre,
         a.fiCategoriaId, c.fcNombre AS fcCategoriaNombre,
         a.fdFechaInstalacion, a.fbActivo, a.fdCreado, a.fiCreadoPor, a.fdModificado, a.fiModificadoPor
  FROM activo a
  INNER JOIN sucursal s ON s.fiId = a.fiSucursalId
  LEFT JOIN ubicacion u ON u.fiId = a.fiUbicacionId
  LEFT JOIN categoria c ON c.fiId = a.fiCategoriaId
  WHERE a.fiId = p_fiId;
END$$

CREATE PROCEDURE sp_catalogo_activo_guardar(
  IN p_fiId INT,
  IN p_fcCodigo VARCHAR(30),
  IN p_fcNombre VARCHAR(150),
  IN p_fcMarca VARCHAR(80),
  IN p_fcModelo VARCHAR(80),
  IN p_fcSerie VARCHAR(80),
  IN p_fcInventario VARCHAR(50),
  IN p_fiSucursalId INT,
  IN p_fiUbicacionId INT,
  IN p_fiCategoriaId INT,
  IN p_fdFechaInstalacion DATE,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE v_codigo VARCHAR(30);
  DECLARE v_pref VARCHAR(30);
  DECLARE v_n INT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el activo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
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
  IF p_fiUbicacionId IS NOT NULL AND p_fiUbicacionId > 0 THEN
    IF NOT EXISTS (SELECT 1 FROM ubicacion WHERE fiId = p_fiUbicacionId AND fiSucursalId = p_fiSucursalId AND fbActivo = 1) THEN
      SELECT 400 AS fiCodigo, 'La ubicación no es válida para la sucursal' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
  END IF;
  IF p_fiCategoriaId IS NOT NULL AND p_fiCategoriaId > 0 THEN
    IF NOT EXISTS (SELECT 1 FROM categoria WHERE fiId = p_fiCategoriaId AND fbActivo = 1) THEN
      SELECT 400 AS fiCodigo, 'La categoría no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
  END IF;

  START TRANSACTION;
  IF p_fiId IS NULL OR p_fiId <= 0 THEN
    -- Código automático: <sucursal>-<NNN>, el siguiente libre.
    IF v_codigo = '' THEN
      SELECT LEFT(UPPER(fcCodigo), 25) INTO v_pref FROM sucursal WHERE fiId = p_fiSucursalId;
      SELECT COUNT(*) INTO v_n FROM activo WHERE fiSucursalId = p_fiSucursalId;
      gen: LOOP
        SET v_n = v_n + 1;
        SET v_codigo = CONCAT(v_pref, '-', LPAD(v_n, 3, '0'));
        IF NOT EXISTS (SELECT 1 FROM activo WHERE fcCodigo = v_codigo) THEN LEAVE gen; END IF;
      END LOOP;
    END IF;
    IF EXISTS (SELECT 1 FROM activo WHERE fcCodigo = v_codigo) THEN
      ROLLBACK;
      SELECT 409 AS fiCodigo, 'Ya existe un activo con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    INSERT INTO activo (fcCodigo, fcNombre, fcMarca, fcModelo, fcSerie, fcInventario, fiSucursalId, fiUbicacionId, fiCategoriaId, fdFechaInstalacion, fiCreadoPor, fbActivo)
    VALUES (
      v_codigo, TRIM(p_fcNombre), NULLIF(TRIM(p_fcMarca), ''), NULLIF(TRIM(p_fcModelo), ''), NULLIF(TRIM(p_fcSerie), ''),
      NULLIF(TRIM(p_fcInventario), ''),
      p_fiSucursalId,
      IF(p_fiUbicacionId IS NULL OR p_fiUbicacionId <= 0, NULL, p_fiUbicacionId),
      IF(p_fiCategoriaId IS NULL OR p_fiCategoriaId <= 0, NULL, p_fiCategoriaId),
      p_fdFechaInstalacion, p_fiUsuarioId, 1
    );
    SET v_id = LAST_INSERT_ID();
    COMMIT;
    SELECT 201 AS fiCodigo, CONCAT('Activo creado con código ', v_codigo) AS fcMensaje, 1 AS fbSucces,
           JSON_OBJECT('activo', v_id, 'codigo', v_codigo, 'nombre', TRIM(p_fcNombre)) AS fjData;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM activo WHERE fiId = p_fiId) THEN
      ROLLBACK;
      SELECT 404 AS fiCodigo, 'El activo no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM activo WHERE fcCodigo = v_codigo AND fiId <> p_fiId) THEN
      ROLLBACK;
      SELECT 409 AS fiCodigo, 'Ya existe un activo con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    UPDATE activo
    SET fcCodigo = v_codigo,
        fcNombre = TRIM(p_fcNombre),
        fcMarca = NULLIF(TRIM(p_fcMarca), ''),
        fcModelo = NULLIF(TRIM(p_fcModelo), ''),
        fcSerie = NULLIF(TRIM(p_fcSerie), ''),
        fcInventario = NULLIF(TRIM(p_fcInventario), ''),
        fiSucursalId = p_fiSucursalId,
        fiUbicacionId = IF(p_fiUbicacionId IS NULL OR p_fiUbicacionId <= 0, NULL, p_fiUbicacionId),
        fiCategoriaId = IF(p_fiCategoriaId IS NULL OR p_fiCategoriaId <= 0, NULL, p_fiCategoriaId),
        fdFechaInstalacion = p_fdFechaInstalacion,
        fdModificado = NOW(),
        fiModificadoPor = p_fiUsuarioId
    WHERE fiId = p_fiId;
    SET v_id = p_fiId;
    COMMIT;
    SELECT 200 AS fiCodigo, 'Activo guardado correctamente' AS fcMensaje, 1 AS fbSucces,
           JSON_OBJECT('activo', v_id, 'codigo', v_codigo, 'nombre', TRIM(p_fcNombre)) AS fjData;
  END IF;
END$$
DELIMITER ;
