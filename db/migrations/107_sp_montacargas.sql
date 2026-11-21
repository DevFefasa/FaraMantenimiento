-- 107_sp_montacargas.sql
-- SP del módulo Montacargas: equipos, opciones, registros (inspección, anomalía, gas, salida, recepción).
-- Callers: MontacargasRepositorio. Respuesta estándar fiCodigo/fcMensaje/fbSucces/fjData.
-- Reglas: horómetro nunca menor al último del equipo; la recepción mueve el equipo (y su activo) a la sucursal destino.
-- Idempotente: DROP PROCEDURE IF EXISTS + CREATE.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/107_sp_montacargas.sql

SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_montacargas_listar;
DROP PROCEDURE IF EXISTS sp_montacargas_obtener;
DROP PROCEDURE IF EXISTS sp_montacargas_guardar;
DROP PROCEDURE IF EXISTS sp_montacargas_activar;
DROP PROCEDURE IF EXISTS sp_montacargas_opcion_listar;
DROP PROCEDURE IF EXISTS sp_montacargas_registro_guardar;
DROP PROCEDURE IF EXISTS sp_montacargas_registro_ticket;
DROP PROCEDURE IF EXISTS sp_montacargas_registro_listar;
DROP PROCEDURE IF EXISTS sp_montacargas_registro_obtener;

DELIMITER $$

CREATE PROCEDURE sp_montacargas_listar(IN p_fiSucursalId INT, IN p_fbSoloActivos TINYINT)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT m.fiId, m.fcCodigo, m.fcNombre, m.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         m.fiUbicacionId, u.fcNombre AS fcUbicacionNombre, m.fiActivoId, a.fcCodigo AS fcActivoCodigo,
         m.fcMarca, m.fcModelo, m.fnHorometro, m.fbActivo,
         (SELECT MAX(r.fdFecha) FROM montacargasregistro r WHERE r.fiMontacargasId = m.fiId AND r.fcTipo = 'INSPECCION') AS fdUltimaInspeccion,
         EXISTS(SELECT 1 FROM montacargasregistro r WHERE r.fiMontacargasId = m.fiId AND r.fcTipo = 'INSPECCION'
                AND r.fdFecha >= CURDATE() AND r.fdFecha < CURDATE() + INTERVAL 1 DAY) AS fbInspeccionHoy
  FROM montacargas m
  JOIN sucursal s ON s.fiId = m.fiSucursalId
  LEFT JOIN ubicacion u ON u.fiId = m.fiUbicacionId
  LEFT JOIN activo a ON a.fiId = m.fiActivoId
  WHERE (p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR m.fiSucursalId = p_fiSucursalId)
    AND (IFNULL(p_fbSoloActivos,0) = 0 OR m.fbActivo = 1)
  ORDER BY s.fcNombre, m.fcNombre;
END$$

CREATE PROCEDURE sp_montacargas_obtener(IN p_fiId INT)
proc: BEGIN
  IF NOT EXISTS (SELECT 1 FROM montacargas WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El montacargas no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT m.fiId, m.fcCodigo, m.fcNombre, m.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         m.fiUbicacionId, u.fcNombre AS fcUbicacionNombre, m.fiActivoId, a.fcCodigo AS fcActivoCodigo,
         m.fcMarca, m.fcModelo, m.fnHorometro, m.fbActivo
  FROM montacargas m
  JOIN sucursal s ON s.fiId = m.fiSucursalId
  LEFT JOIN ubicacion u ON u.fiId = m.fiUbicacionId
  LEFT JOIN activo a ON a.fiId = m.fiActivoId
  WHERE m.fiId = p_fiId;
END$$

CREATE PROCEDURE sp_montacargas_guardar(
  IN p_fiId INT, IN p_fcCodigo VARCHAR(30), IN p_fcNombre VARCHAR(150), IN p_fiSucursalId INT,
  IN p_fiUbicacionId INT, IN p_fiActivoId INT, IN p_fcMarca VARCHAR(80), IN p_fcModelo VARCHAR(80),
  IN p_fnHorometro DECIMAL(10,1), IN p_fiUsuarioId INT)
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
           fnHorometro = IFNULL(p_fnHorometro,0), fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
     WHERE fiId = p_fiId;
    SET v_id = p_fiId;
  ELSE
    INSERT INTO montacargas (fcCodigo, fcNombre, fiSucursalId, fiUbicacionId, fiActivoId, fcMarca, fcModelo, fnHorometro, fiCreadoPor, fbActivo)
    VALUES (TRIM(p_fcCodigo), TRIM(p_fcNombre), p_fiSucursalId, v_ubi, v_act, NULLIF(TRIM(p_fcMarca),''), NULLIF(TRIM(p_fcModelo),''),
            IFNULL(p_fnHorometro,0), p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID();
  END IF;
  COMMIT;
  SELECT IF(IFNULL(p_fiId,0) > 0, 200, 201) AS fiCodigo, 'Montacargas guardado correctamente' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('montacargas', v_id) AS fjData;
END$$

CREATE PROCEDURE sp_montacargas_activar(IN p_fiId INT, IN p_fbActivo TINYINT, IN p_fiUsuarioId INT)
proc: BEGIN
  IF NOT EXISTS (SELECT 1 FROM montacargas WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El montacargas no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  UPDATE montacargas SET fbActivo = IF(IFNULL(p_fbActivo,0) = 1, 1, 0), fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
   WHERE fiId = p_fiId;
  SELECT 200 AS fiCodigo, IF(IFNULL(p_fbActivo,0) = 1, 'Montacargas activado', 'Montacargas desactivado') AS fcMensaje,
         1 AS fbSucces, JSON_OBJECT('montacargas', p_fiId) AS fjData;
END$$

CREATE PROCEDURE sp_montacargas_opcion_listar()
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT fiId, fcGrupo, fcCodigo, fcNombre, fiOrden, fbObligatorio
  FROM montacargasopcion WHERE fbActivo = 1
  ORDER BY fcGrupo, fiOrden, fcNombre;
END$$

-- p_fjDetalle: JSON array [{"o": fiOpcionId, "v": "BUENO|MALO|NA|SI"}, ...]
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

CREATE PROCEDURE sp_montacargas_registro_ticket(IN p_fiId INT, IN p_fiTicketId INT)
proc: BEGIN
  IF NOT EXISTS (SELECT 1 FROM montacargasregistro WHERE fiId = p_fiId) OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId) THEN
    SELECT 404 AS fiCodigo, 'Registro o ticket no encontrado' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  UPDATE montacargasregistro SET fiTicketId = p_fiTicketId WHERE fiId = p_fiId;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('montacargasregistro', p_fiId, 'ticket', p_fiTicketId) AS fjData;
END$$

-- p_fiUsuarioId: si viene, solo los registros de ese usuario (sin permiso de gestión).
CREATE PROCEDURE sp_montacargas_registro_listar(
  IN p_fdDesde DATE, IN p_fdHasta DATE, IN p_fiSucursalId INT, IN p_fiMontacargasId INT,
  IN p_fcTipo VARCHAR(20), IN p_fiUsuarioId INT)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT r.fiId, r.fdFecha, r.fcTipo, r.fcTurno, r.fnHorometro, r.fiMontacargasId,
         m.fcCodigo AS fcMontacargasCodigo, m.fcNombre AS fcMontacargasNombre,
         r.fiSucursalId, s.fcNombre AS fcSucursalNombre, r.fiUsuarioId, u.fcNombre AS fcUsuarioNombre,
         r.fcResultado, r.fcPuedeOperar, r.fbCondicionInsegura, r.fnLibrasGas,
         c.fcNombre AS fcCondicionNombre, d.fcNombre AS fcSucursalDestinoNombre,
         r.fiTicketId, t.fcNumero AS fcTicketNumero,
         (SELECT COUNT(*) FROM montacargasregistrodetalle x WHERE x.fiRegistroId = r.fiId AND x.fcValor = 'MALO') AS fiMalos
  FROM montacargasregistro r
  JOIN montacargas m ON m.fiId = r.fiMontacargasId
  JOIN sucursal s ON s.fiId = r.fiSucursalId
  JOIN usuario u ON u.fiId = r.fiUsuarioId
  LEFT JOIN montacargasopcion c ON c.fiId = r.fiCondicionId
  LEFT JOIN sucursal d ON d.fiId = r.fiSucursalDestinoId
  LEFT JOIN ticket t ON t.fiId = r.fiTicketId
  WHERE (p_fdDesde IS NULL OR r.fdFecha >= p_fdDesde)
    AND (p_fdHasta IS NULL OR r.fdFecha < p_fdHasta + INTERVAL 1 DAY)
    AND (IFNULL(p_fiSucursalId,0) <= 0 OR r.fiSucursalId = p_fiSucursalId)
    AND (IFNULL(p_fiMontacargasId,0) <= 0 OR r.fiMontacargasId = p_fiMontacargasId)
    AND (TRIM(IFNULL(p_fcTipo,'')) = '' OR r.fcTipo = p_fcTipo)
    AND (IFNULL(p_fiUsuarioId,0) <= 0 OR r.fiUsuarioId = p_fiUsuarioId)
  ORDER BY r.fdFecha DESC, r.fiId DESC
  LIMIT 2000;
END$$

CREATE PROCEDURE sp_montacargas_registro_obtener(IN p_fiId INT)
proc: BEGIN
  IF NOT EXISTS (SELECT 1 FROM montacargasregistro WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El registro no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT r.*, m.fcCodigo AS fcMontacargasCodigo, m.fcNombre AS fcMontacargasNombre,
         s.fcNombre AS fcSucursalNombre, ub.fcNombre AS fcUbicacionNombre, u.fcNombre AS fcUsuarioNombre,
         mt.fcNombre AS fcMotivoTrasladoNombre, c.fcNombre AS fcCondicionNombre, c.fcCodigo AS fcCondicionCodigo,
         so.fcNombre AS fcSucursalOrigenNombre, sd.fcNombre AS fcSucursalDestinoNombre, t.fcNumero AS fcTicketNumero
  FROM montacargasregistro r
  JOIN montacargas m ON m.fiId = r.fiMontacargasId
  JOIN sucursal s ON s.fiId = r.fiSucursalId
  LEFT JOIN ubicacion ub ON ub.fiId = r.fiUbicacionId
  JOIN usuario u ON u.fiId = r.fiUsuarioId
  LEFT JOIN montacargasopcion mt ON mt.fiId = r.fiMotivoTrasladoId
  LEFT JOIN montacargasopcion c ON c.fiId = r.fiCondicionId
  LEFT JOIN sucursal so ON so.fiId = r.fiSucursalOrigenId
  LEFT JOIN sucursal sd ON sd.fiId = r.fiSucursalDestinoId
  LEFT JOIN ticket t ON t.fiId = r.fiTicketId
  WHERE r.fiId = p_fiId;
  SELECT d.fiOpcionId, o.fcGrupo, o.fcCodigo, o.fcNombre, o.fiOrden, d.fcValor
  FROM montacargasregistrodetalle d
  JOIN montacargasopcion o ON o.fiId = d.fiOpcionId
  WHERE d.fiRegistroId = p_fiId
  ORDER BY o.fcGrupo, o.fiOrden;
END$$

DELIMITER ;
