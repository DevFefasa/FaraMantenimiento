-- 160: lista de montacargas de FEFASA (M1 a M61, Excel de Carlos Segura), con bodega y combustible.
-- Sucursal nueva "Taller de montacargas" (depósito). M18 y M26 entran inactivos (descartados).
-- Los 6 equipos de ejemplo (PLANTA_*-MONT-n) se desactivan, no se borran, solo la primera vez.
-- La recepción de un traslado actualiza la bodega. Requiere la 159. Idempotente: no pisa equipos que ya existan.
SET NAMES utf8mb4;

ALTER TABLE montacargas ADD COLUMN IF NOT EXISTS fcBodega VARCHAR(150) NULL AFTER fcModelo;
ALTER TABLE montacargas ADD COLUMN IF NOT EXISTS fcCombustible VARCHAR(40) NULL AFTER fcBodega;

INSERT IGNORE INTO sucursal (fcCodigo, fcNombre, fcTipo, fiRegionId, fbActivo)
SELECT 'TALLER_MONTACARGAS', 'Taller de montacargas', 'SUCURSAL', fiId, 1 FROM region WHERE fcCodigo = 'NORTE';

INSERT IGNORE INTO montacargas (fcCodigo, fcNombre, fiSucursalId, fcMarca, fcBodega, fcCombustible, fbActivo)
SELECT x.fcCodigo, CONCAT('Montacargas ', x.fcCodigo), s.fiId, x.fcMarca, x.fcBodega, x.fcCombustible, x.fbActivo
FROM (
  SELECT 'M1' AS fcCodigo, 'PLANTA_CMY' AS fcSucursal, '5008' AS fcBodega, 'TMC' AS fcMarca, 'Gas LP' AS fcCombustible, 1 AS fbActivo
  UNION ALL SELECT 'M2', 'PLANTA_CA5', '3004', 'Yale', 'Gas LP', 1
  UNION ALL SELECT 'M3', 'PLANTA_CA5', '3002', 'Yale', 'Diésel', 1
  UNION ALL SELECT 'M4', 'PLANTA_SCY', 'Tienda', 'TCM', 'Gas LP', 1
  UNION ALL SELECT 'M5', 'TEGUCIGALPA', '6001', 'TCM', 'Diésel', 1
  UNION ALL SELECT 'M6', 'PLANTA_CA5', '3001', 'Yale', 'Gas LP', 1
  UNION ALL SELECT 'M7', 'S105', '105', 'Hyster', 'Gas LP', 1
  UNION ALL SELECT 'M8', 'PLANTA_CMY', 'AFSA CMY', 'Yale', 'Gas LP', 1
  UNION ALL SELECT 'M9', 'PLANTA_CA5', '3002', 'TCM', 'Gas LP', 1
  UNION ALL SELECT 'M10', 'PLANTA_CMY', '5002', 'Disagro', 'Gas LP', 1
  UNION ALL SELECT 'M11', 'PLANTA_CMY', '5001', 'Disagro', 'Gas LP', 1
  UNION ALL SELECT 'M12', 'PLANTA_CA5', '3000', 'Disagro', 'Gas LP', 1
  UNION ALL SELECT 'M13', 'PLANTA_CA5', '3003', 'Yale', 'Gas LP', 1
  UNION ALL SELECT 'M14', 'PLANTA_CMY', '5002', 'TCM', 'Diésel', 1
  UNION ALL SELECT 'M15', 'PLANTA_CA5', '3008 Vigas', 'Hyster', 'Diésel', 1
  UNION ALL SELECT 'M16', 'PLANTA_CMY', 'AFSA CMY', 'CAT', NULL, 1
  UNION ALL SELECT 'M17', 'GUADALUPE', 'GLP', 'TCM', 'Gas LP', 1
  UNION ALL SELECT 'M18', 'PLANTA_CA5', 'CA5', NULL, NULL, 0
  UNION ALL SELECT 'M19', 'PLANTA_CMY', 'AFSA CMY', 'Hyster', 'Diésel', 1
  UNION ALL SELECT 'M20', 'PLANTA_CA5', '3005 AFSA', 'Hyundai', 'Diésel', 1
  UNION ALL SELECT 'M21', 'TEGUCIGALPA', '6002', 'Hyundai', 'Diésel', 1
  UNION ALL SELECT 'M22', 'SAN_LORENZO', '7004', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M23', 'S105', '105', 'Hyster', 'Gas LP', 1
  UNION ALL SELECT 'M24', 'PLANTA_CA5', 'CA5', 'Clark', 'Gas LP', 1
  UNION ALL SELECT 'M25', 'PLANTA_CA5', '3004', 'Hyundai', 'Diésel', 1
  UNION ALL SELECT 'M26', 'PLANTA_CA5', 'CA5', NULL, NULL, 0
  UNION ALL SELECT 'M27', 'GUADALUPE', 'GLP', 'Hyster', 'Gas LP', 1
  UNION ALL SELECT 'M28', 'TEGUCIGALPA', 'Apoyo limpieza', 'TCM', 'Diésel', 1
  UNION ALL SELECT 'M29', 'SAN_LORENZO', '7004', 'RUM', 'Diésel', 1
  UNION ALL SELECT 'M30', 'PLANTA_SCY', 'Taller', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M31', 'PLANTA_CA5', '3001', 'RUM', 'Diésel', 1
  UNION ALL SELECT 'M32', 'SAN_LORENZO', '7004', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M33', 'SAN_LORENZO', '7002', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M34', 'SAN_LORENZO', '7004', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M35', 'SAN_LORENZO', '7004', 'RUM', 'Diésel', 1
  UNION ALL SELECT 'M36', 'PLANTA_CA5', 'Taller · 3008 Vigas', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M37', 'PLANTA_CMY', 'AFSA CMY', 'RUM', NULL, 1
  UNION ALL SELECT 'M38', 'PLANTA_SCY', 'AFSA', 'RUM', NULL, 1
  UNION ALL SELECT 'M39', 'PLANTA_CMY', 'AFSA CMY', NULL, 'Gas LP', 1
  UNION ALL SELECT 'M40', 'PLANTA_CA5', '3004', 'MIMA', 'Eléctrico', 1
  UNION ALL SELECT 'M41', 'PLANTA_CA5', '3004', 'MIMA', 'Eléctrico', 1
  UNION ALL SELECT 'M42', 'PLANTA_CA5', '3000', 'MIMA', 'Eléctrico', 1
  UNION ALL SELECT 'M43', 'PLANTA_CA5', '3000', 'MIMA', 'Eléctrico', 1
  UNION ALL SELECT 'M44', 'PLANTA_CA5', '3000', 'MIMA', 'Eléctrico', 1
  UNION ALL SELECT 'M45', 'GUADALUPE', 'GLP', 'MIMA', 'Eléctrico', 1
  UNION ALL SELECT 'M46', 'TALLER_MONTACARGAS', 'Depósito taller · Disponible', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M47', 'TALLER_MONTACARGAS', 'Depósito taller · Disponible', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M48', 'TALLER_MONTACARGAS', 'Depósito taller · Disponible', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M49', 'PLANTA_CA5', '3008 Vigas', 'RUM', 'Diésel', 1
  UNION ALL SELECT 'M50', 'SAN_LORENZO', '7004', 'RUM', 'Diésel', 1
  UNION ALL SELECT 'M51', 'SAN_LORENZO', '7004', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M52', 'PLANTA_CMY', 'AFSA CMY', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M53', 'PLANTA_SCY', 'AFSA', 'RUM', NULL, 1
  UNION ALL SELECT 'M54', 'SAN_LORENZO', 'Taller · 7004', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M55', 'PLANTA_SCY', 'AFSA', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M56', 'SAN_LORENZO', 'Taller · 7004', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M57', 'TALLER_MONTACARGAS', 'Depósito taller · Disponible', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M58', 'PLANTA_CA5', '3005 AFSA', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M59', 'TALLER_MONTACARGAS', 'Depósito taller · Disponible', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M60', 'TALLER_MONTACARGAS', 'Depósito taller · Disponible', 'RUM', 'Gas LP', 1
  UNION ALL SELECT 'M61', 'SAN_LORENZO', '7004', 'Yale', 'Gas LP', 1
) x
JOIN sucursal s ON s.fcCodigo = x.fcSucursal COLLATE utf8mb4_unicode_ci;

UPDATE montacargas SET fbActivo = 0, fdModificado = NOW()
 WHERE fcCodigo IN ('PLANTA_CA5-MONT-1','PLANTA_CA5-MONT-2','PLANTA_CMY-MONT-1','PLANTA_CMY-MONT-2','PLANTA_SCY-MONT-1','PLANTA_SCY-MONT-2')
   AND NOT EXISTS (SELECT 1 FROM migracion WHERE fiNumero = 160);

DROP PROCEDURE IF EXISTS sp_montacargas_listar;
DROP PROCEDURE IF EXISTS sp_montacargas_obtener;
DROP PROCEDURE IF EXISTS sp_montacargas_guardar;
DROP PROCEDURE IF EXISTS sp_montacargas_registro_guardar;

DELIMITER $$

CREATE PROCEDURE sp_montacargas_listar(IN p_fiSucursalId INT, IN p_fbSoloActivos TINYINT)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT m.fiId, m.fcCodigo, m.fcNombre, m.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         m.fiUbicacionId, u.fcNombre AS fcUbicacionNombre, m.fiActivoId, a.fcCodigo AS fcActivoCodigo,
         m.fcMarca, m.fcModelo, m.fcBodega, m.fcCombustible, m.fnHorometro, m.fbActivo,
         (SELECT MAX(r.fdFecha) FROM montacargasregistro r WHERE r.fiMontacargasId = m.fiId AND r.fcTipo = 'INSPECCION') AS fdUltimaInspeccion,
         EXISTS(SELECT 1 FROM montacargasregistro r WHERE r.fiMontacargasId = m.fiId AND r.fcTipo = 'INSPECCION'
                AND r.fdFecha >= CURDATE() AND r.fdFecha < CURDATE() + INTERVAL 1 DAY) AS fbInspeccionHoy
  FROM montacargas m
  JOIN sucursal s ON s.fiId = m.fiSucursalId
  LEFT JOIN ubicacion u ON u.fiId = m.fiUbicacionId
  LEFT JOIN activo a ON a.fiId = m.fiActivoId
  WHERE (p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR m.fiSucursalId = p_fiSucursalId)
    AND (IFNULL(p_fbSoloActivos,0) = 0 OR m.fbActivo = 1)
  ORDER BY s.fcNombre, CHAR_LENGTH(m.fcCodigo), m.fcCodigo;
END$$

CREATE PROCEDURE sp_montacargas_obtener(IN p_fiId INT)
proc: BEGIN
  IF NOT EXISTS (SELECT 1 FROM montacargas WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El montacargas no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT m.fiId, m.fcCodigo, m.fcNombre, m.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         m.fiUbicacionId, u.fcNombre AS fcUbicacionNombre, m.fiActivoId, a.fcCodigo AS fcActivoCodigo,
         m.fcMarca, m.fcModelo, m.fcBodega, m.fcCombustible, m.fnHorometro, m.fbActivo
  FROM montacargas m
  JOIN sucursal s ON s.fiId = m.fiSucursalId
  LEFT JOIN ubicacion u ON u.fiId = m.fiUbicacionId
  LEFT JOIN activo a ON a.fiId = m.fiActivoId
  WHERE m.fiId = p_fiId;
END$$

CREATE PROCEDURE sp_montacargas_guardar(
  IN p_fiId INT, IN p_fcCodigo VARCHAR(30), IN p_fcNombre VARCHAR(150), IN p_fiSucursalId INT,
  IN p_fiUbicacionId INT, IN p_fiActivoId INT, IN p_fcMarca VARCHAR(80), IN p_fcModelo VARCHAR(80),
  IN p_fnHorometro DECIMAL(10,1), IN p_fcBodega VARCHAR(150), IN p_fcCombustible VARCHAR(40), IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE v_ubi INT;
  DECLARE v_act INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SET v_ubi = IF(IFNULL(p_fiUbicacionId,0) > 0, p_fiUbicacionId, NULL);
  SET v_act = IF(IFNULL(p_fiActivoId,0) > 0, p_fiActivoId, NULL);

  IF TRIM(IFNULL(p_fcCodigo,'')) = '' OR TRIM(IFNULL(p_fcNombre,'')) = '' THEN
    SELECT 400 AS fiCodigo, 'El código y el nombre son obligatorios' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM sucursal WHERE fiId = p_fiSucursalId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La sucursal no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_ubi IS NOT NULL AND NOT EXISTS (SELECT 1 FROM ubicacion WHERE fiId = v_ubi AND fiSucursalId = p_fiSucursalId) THEN
    SELECT 400 AS fiCodigo, 'La ubicación no pertenece a la sucursal' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_act IS NOT NULL AND NOT EXISTS (SELECT 1 FROM activo WHERE fiId = v_act) THEN
    SELECT 400 AS fiCodigo, 'El activo no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF IFNULL(p_fnHorometro,0) < 0 THEN
    SELECT 400 AS fiCodigo, 'El horómetro no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF EXISTS (SELECT 1 FROM montacargas WHERE fcCodigo = TRIM(p_fcCodigo) AND fiId <> IFNULL(p_fiId,0)) THEN
    SELECT 409 AS fiCodigo, 'Ya existe un montacargas con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_act IS NOT NULL AND EXISTS (SELECT 1 FROM montacargas WHERE fiActivoId = v_act AND fiId <> IFNULL(p_fiId,0)) THEN
    SELECT 409 AS fiCodigo, 'Ese activo ya está vinculado a otro montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  IF IFNULL(p_fiId,0) > 0 THEN
    IF NOT EXISTS (SELECT 1 FROM montacargas WHERE fiId = p_fiId) THEN
      ROLLBACK;
      SELECT 404 AS fiCodigo, 'El montacargas no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    UPDATE montacargas SET fcCodigo = TRIM(p_fcCodigo), fcNombre = TRIM(p_fcNombre), fiSucursalId = p_fiSucursalId,
           fiUbicacionId = v_ubi, fiActivoId = v_act, fcMarca = NULLIF(TRIM(p_fcMarca),''), fcModelo = NULLIF(TRIM(p_fcModelo),''),
           fcBodega = NULLIF(TRIM(p_fcBodega),''), fcCombustible = NULLIF(TRIM(p_fcCombustible),''),
           fnHorometro = IFNULL(p_fnHorometro,0), fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
     WHERE fiId = p_fiId;
    SET v_id = p_fiId;
  ELSE
    INSERT INTO montacargas (fcCodigo, fcNombre, fiSucursalId, fiUbicacionId, fiActivoId, fcMarca, fcModelo, fcBodega, fcCombustible, fnHorometro, fiCreadoPor, fbActivo)
    VALUES (TRIM(p_fcCodigo), TRIM(p_fcNombre), p_fiSucursalId, v_ubi, v_act, NULLIF(TRIM(p_fcMarca),''), NULLIF(TRIM(p_fcModelo),''),
            NULLIF(TRIM(p_fcBodega),''), NULLIF(TRIM(p_fcCombustible),''), IFNULL(p_fnHorometro,0), p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID();
  END IF;
  COMMIT;
  SELECT IF(IFNULL(p_fiId,0) > 0, 200, 201) AS fiCodigo, 'Montacargas guardado correctamente' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('montacargas', v_id) AS fjData;
END$$

CREATE PROCEDURE sp_montacargas_registro_guardar(
  IN p_fiMontacargasId INT, IN p_fcTipo VARCHAR(20), IN p_fcTurno VARCHAR(20), IN p_fnHorometro DECIMAL(10,1),
  IN p_fcResultado VARCHAR(20), IN p_fbAnomalia TINYINT, IN p_fcDescripcionFalla TEXT, IN p_fcDetalleRuido TEXT,
  IN p_fcPuedeOperar VARCHAR(20), IN p_fnLibrasGas DECIMAL(10,2), IN p_fbCondicionInsegura TINYINT,
  IN p_fiMotivoTrasladoId INT, IN p_fiSucursalOrigenId INT, IN p_fcAreaOrigen VARCHAR(150),
  IN p_fiSucursalDestinoId INT, IN p_fcAreaDestino VARCHAR(150), IN p_fcResponsable VARCHAR(150),
  IN p_fiCondicionId INT, IN p_fcAutoriza VARCHAR(150), IN p_fcObservaciones TEXT,
  IN p_fjDetalle LONGTEXT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE v_suc INT;
  DECLARE v_ubi INT;
  DECLARE v_act INT;
  DECLARE v_horo DECIMAL(10,1);
  DECLARE v_n INT DEFAULT 0;
  DECLARE v_i INT DEFAULT 0;
  DECLARE v_op INT;
  DECLARE v_val VARCHAR(10);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el registro del montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SELECT fiSucursalId, fiUbicacionId, fiActivoId, fnHorometro INTO v_suc, v_ubi, v_act, v_horo
    FROM montacargas WHERE fiId = p_fiMontacargasId AND fbActivo = 1;
  IF v_suc IS NULL THEN
    SELECT 404 AS fiCodigo, 'El montacargas no existe o está inactivo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM usuario WHERE fiId = p_fiUsuarioId AND fbActivo = 1) THEN
    SELECT 401 AS fiCodigo, 'El usuario no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF IFNULL(p_fcTipo,'') NOT IN ('INSPECCION','ANOMALIA','GAS','SALIDA','RECEPCION') THEN
    SELECT 400 AS fiCodigo, 'El tipo de registro no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF IFNULL(p_fcTurno,'') NOT IN ('DIA','NOCHE','DESCARGA') THEN
    SELECT 400 AS fiCodigo, 'El turno no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fnHorometro IS NULL OR p_fnHorometro < 0 THEN
    SELECT 400 AS fiCodigo, 'El horómetro es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fnHorometro < v_horo THEN
    SELECT 409 AS fiCodigo, CONCAT('El horómetro (', p_fnHorometro, ') no puede ser menor al último registrado (', v_horo, ')') AS fcMensaje,
           0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fjDetalle IS NOT NULL AND TRIM(p_fjDetalle) <> '' THEN
    IF JSON_VALID(p_fjDetalle) = 0 THEN
      SELECT 400 AS fiCodigo, 'El detalle del registro no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    SET v_n = IFNULL(JSON_LENGTH(p_fjDetalle), 0);
  END IF;

  START TRANSACTION;
  INSERT INTO montacargasregistro (
    fiMontacargasId, fiSucursalId, fiUbicacionId, fiUsuarioId, fcTipo, fcTurno, fnHorometro, fdFecha,
    fcResultado, fbAnomalia, fcDescripcionFalla, fcDetalleRuido, fcPuedeOperar, fnLibrasGas, fbCondicionInsegura,
    fiMotivoTrasladoId, fiSucursalOrigenId, fcAreaOrigen, fiSucursalDestinoId, fcAreaDestino, fcResponsable,
    fiCondicionId, fcAutoriza, fcObservaciones, fiCreadoPor)
  VALUES (
    p_fiMontacargasId,
    IF(p_fcTipo = 'RECEPCION' AND IFNULL(p_fiSucursalDestinoId,0) > 0, p_fiSucursalDestinoId, v_suc),
    IF(p_fcTipo = 'RECEPCION' AND IFNULL(p_fiSucursalDestinoId,0) > 0 AND p_fiSucursalDestinoId <> v_suc, NULL, v_ubi),
    p_fiUsuarioId, p_fcTipo, p_fcTurno, p_fnHorometro, NOW(),
    NULLIF(TRIM(p_fcResultado),''), p_fbAnomalia, NULLIF(TRIM(p_fcDescripcionFalla),''), NULLIF(TRIM(p_fcDetalleRuido),''),
    NULLIF(TRIM(p_fcPuedeOperar),''), p_fnLibrasGas, p_fbCondicionInsegura,
    IF(IFNULL(p_fiMotivoTrasladoId,0) > 0, p_fiMotivoTrasladoId, NULL),
    IF(IFNULL(p_fiSucursalOrigenId,0) > 0, p_fiSucursalOrigenId, NULL), NULLIF(TRIM(p_fcAreaOrigen),''),
    IF(IFNULL(p_fiSucursalDestinoId,0) > 0, p_fiSucursalDestinoId, NULL), NULLIF(TRIM(p_fcAreaDestino),''),
    NULLIF(TRIM(p_fcResponsable),''),
    IF(IFNULL(p_fiCondicionId,0) > 0, p_fiCondicionId, NULL), NULLIF(TRIM(p_fcAutoriza),''),
    NULLIF(TRIM(p_fcObservaciones),''), p_fiUsuarioId);
  SET v_id = LAST_INSERT_ID();

  WHILE v_i < v_n DO
    SET v_op = CAST(JSON_VALUE(p_fjDetalle, CONCAT('$[', v_i, '].o')) AS UNSIGNED);
    SET v_val = UPPER(JSON_VALUE(p_fjDetalle, CONCAT('$[', v_i, '].v')));
    IF v_val NOT IN ('BUENO','MALO','NA','SI') OR NOT EXISTS (SELECT 1 FROM montacargasopcion WHERE fiId = v_op AND fbActivo = 1) THEN
      ROLLBACK;
      SELECT 400 AS fiCodigo, 'Una respuesta del checklist no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    INSERT INTO montacargasregistrodetalle (fiRegistroId, fiOpcionId, fcValor) VALUES (v_id, v_op, v_val)
      ON DUPLICATE KEY UPDATE fcValor = VALUES(fcValor);
    SET v_i = v_i + 1;
  END WHILE;

  UPDATE montacargas SET fnHorometro = GREATEST(fnHorometro, p_fnHorometro) WHERE fiId = p_fiMontacargasId;

  -- La recepción mueve el equipo (y su activo) a la sucursal destino.
  IF p_fcTipo = 'RECEPCION' AND IFNULL(p_fiSucursalDestinoId,0) > 0
     AND (p_fiSucursalDestinoId <> v_suc OR TRIM(IFNULL(p_fcAreaDestino,'')) <> '') THEN
    UPDATE montacargas SET fcBodega = NULLIF(TRIM(p_fcAreaDestino),'') WHERE fiId = p_fiMontacargasId;
  END IF;
  IF p_fcTipo = 'RECEPCION' AND IFNULL(p_fiSucursalDestinoId,0) > 0 AND p_fiSucursalDestinoId <> v_suc THEN
    UPDATE montacargas SET fiSucursalId = p_fiSucursalDestinoId, fiUbicacionId = NULL, fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
     WHERE fiId = p_fiMontacargasId;
    IF v_act IS NOT NULL THEN
      UPDATE activo SET fiSucursalId = p_fiSucursalDestinoId, fiUbicacionId = NULL, fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
       WHERE fiId = v_act;
    END IF;
  END IF;
  COMMIT;

  SELECT 201 AS fiCodigo, 'Registro guardado correctamente' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('montacargasregistro', v_id) AS fjData;
END$$

DELIMITER ;

CALL sp_migracion_registrar(160, '160_montacargas_lista');
SELECT COUNT(*) AS montacargas_cargados, SUM(fbActivo) AS activos FROM montacargas WHERE fcCodigo REGEXP '^M[0-9]+$';
