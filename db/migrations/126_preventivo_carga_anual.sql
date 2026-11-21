-- 126: carga anual de preventivos (veces/año, duración, paquete) + confirmar calendario + generar sobre pendientes.
-- Reutiliza planpreventivo / planpreventivoejecucion / sp_preventivo_generar_tickets (mig 55-58).
-- Idempotente. NO toca tickets crear/obtener.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/126_preventivo_carga_anual.sql

SET NAMES utf8mb4;

ALTER TABLE planpreventivo
  ADD COLUMN IF NOT EXISTS fiVecesAnio INT NOT NULL DEFAULT 1 AFTER fiFrecuenciaDias,
  ADD COLUMN IF NOT EXISTS fiDuracionDias INT NOT NULL DEFAULT 1 AFTER fiVecesAnio,
  ADD COLUMN IF NOT EXISTS fdFechaInicio DATE NULL AFTER fiDuracionDias,
  ADD COLUMN IF NOT EXISTS fiAnioPlan INT NULL AFTER fdFechaInicio,
  ADD COLUMN IF NOT EXISTS fcPaquete VARCHAR(100) NULL AFTER fiAnioPlan;

ALTER TABLE planpreventivoejecucion
  MODIFY COLUMN fdGenerado DATETIME NULL;

DROP PROCEDURE IF EXISTS sp_preventivo_listar;
DROP PROCEDURE IF EXISTS sp_preventivo_obtener;
DROP PROCEDURE IF EXISTS sp_preventivo_guardar;
DROP PROCEDURE IF EXISTS sp_preventivo_fechas_ocupadas;
DROP PROCEDURE IF EXISTS sp_preventivo_confirmar_anual;
DROP PROCEDURE IF EXISTS sp_preventivo_generar_tickets;

DELIMITER $$

CREATE PROCEDURE sp_preventivo_listar(
  IN p_fiSucursalId INT,
  IN p_fbSoloActivos TINYINT
)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT
    p.fiId, p.fcNombre, p.fiActivoId, a.fcNombre AS fcActivoNombre, a.fcCodigo AS fcActivoCodigo,
    p.fiSucursalId, s.fcNombre AS fcSucursalNombre,
    p.fiUbicacionId, u.fcNombre AS fcUbicacionNombre,
    p.fiCategoriaId, c.fcNombre AS fcCategoriaNombre,
    p.fiPrioridadId, pr.fcNombre AS fcPrioridadNombre, pr.fcColor AS fcPrioridadColor,
    p.fcDescripcion, p.fiFrecuenciaDias, p.fiVecesAnio, p.fiDuracionDias,
    p.fdFechaInicio, p.fiAnioPlan, p.fcPaquete,
    p.fdProximaFecha, p.fiDiasAnticipacion,
    p.fiTecnicoId, t.fcNombre AS fcTecnicoNombre,
    p.fiProveedorId, pv.fcNombre AS fcProveedorNombre,
    p.fbActivo, p.fdCreado, p.fdModificado
  FROM planpreventivo p
  JOIN sucursal s ON s.fiId = p.fiSucursalId
  JOIN categoria c ON c.fiId = p.fiCategoriaId
  JOIN prioridad pr ON pr.fiId = p.fiPrioridadId
  LEFT JOIN activo a ON a.fiId = p.fiActivoId
  LEFT JOIN ubicacion u ON u.fiId = p.fiUbicacionId
  LEFT JOIN tecnico t ON t.fiId = p.fiTecnicoId
  LEFT JOIN proveedor pv ON pv.fiId = p.fiProveedorId
  WHERE (p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR p.fiSucursalId = p_fiSucursalId)
    AND (IFNULL(p_fbSoloActivos, 0) = 0 OR p.fbActivo = 1)
  ORDER BY p.fcPaquete, p.fdProximaFecha, p.fcNombre;
END$$

CREATE PROCEDURE sp_preventivo_obtener(IN p_fiId INT)
proc: BEGIN
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM planpreventivo WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El plan preventivo no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('planpreventivo', p_fiId) AS fjData;
  SELECT
    p.fiId, p.fcNombre, p.fiActivoId, a.fcNombre AS fcActivoNombre, a.fcCodigo AS fcActivoCodigo,
    p.fiSucursalId, s.fcNombre AS fcSucursalNombre,
    p.fiUbicacionId, u.fcNombre AS fcUbicacionNombre,
    p.fiCategoriaId, c.fcNombre AS fcCategoriaNombre,
    p.fiPrioridadId, pr.fcNombre AS fcPrioridadNombre, pr.fcColor AS fcPrioridadColor,
    p.fcDescripcion, p.fiFrecuenciaDias, p.fiVecesAnio, p.fiDuracionDias,
    p.fdFechaInicio, p.fiAnioPlan, p.fcPaquete,
    p.fdProximaFecha, p.fiDiasAnticipacion,
    p.fiTecnicoId, t.fcNombre AS fcTecnicoNombre,
    p.fiProveedorId, pv.fcNombre AS fcProveedorNombre,
    p.fbActivo, p.fdCreado, p.fiCreadoPor, p.fdModificado, p.fiModificadoPor
  FROM planpreventivo p
  JOIN sucursal s ON s.fiId = p.fiSucursalId
  JOIN categoria c ON c.fiId = p.fiCategoriaId
  JOIN prioridad pr ON pr.fiId = p.fiPrioridadId
  LEFT JOIN activo a ON a.fiId = p.fiActivoId
  LEFT JOIN ubicacion u ON u.fiId = p.fiUbicacionId
  LEFT JOIN tecnico t ON t.fiId = p.fiTecnicoId
  LEFT JOIN proveedor pv ON pv.fiId = p.fiProveedorId
  WHERE p.fiId = p_fiId;
  SELECT e.fiId, e.fiPlanId, e.fdFechaProgramada, e.fiTicketId, e.fdGenerado,
         tk.fcNumero AS fcTicketNumero, est.fcCodigo AS fcEstadoCodigo, est.fcNombre AS fcEstadoNombre
  FROM planpreventivoejecucion e
  LEFT JOIN ticket tk ON tk.fiId = e.fiTicketId
  LEFT JOIN estado est ON est.fiId = tk.fiEstadoId
  WHERE e.fiPlanId = p_fiId
  ORDER BY e.fdFechaProgramada DESC
  LIMIT 50;
END$$

CREATE PROCEDURE sp_preventivo_guardar(
  IN p_fiId INT, IN p_fcNombre VARCHAR(150), IN p_fiActivoId INT, IN p_fiSucursalId INT,
  IN p_fiUbicacionId INT, IN p_fiCategoriaId INT, IN p_fiPrioridadId INT, IN p_fcDescripcion TEXT,
  IN p_fiFrecuenciaDias INT, IN p_fiVecesAnio INT, IN p_fiDuracionDias INT, IN p_fdFechaInicio DATE,
  IN p_fiAnioPlan INT, IN p_fcPaquete VARCHAR(100), IN p_fdProximaFecha DATE, IN p_fiDiasAnticipacion INT,
  IN p_fiTecnicoId INT, IN p_fiProveedorId INT, IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT; DECLARE v_freq INT; DECLARE v_veces INT; DECLARE v_dur INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el plan preventivo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  SET v_veces = IFNULL(NULLIF(p_fiVecesAnio, 0), 1);
  SET v_dur = IFNULL(NULLIF(p_fiDuracionDias, 0), 1);
  SET v_freq = IFNULL(NULLIF(p_fiFrecuenciaDias, 0), GREATEST(1, FLOOR(365 / v_veces)));
  IF TRIM(IFNULL(p_fcNombre,'')) = '' THEN SELECT 400 AS fiCodigo, 'El nombre es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR NOT EXISTS (SELECT 1 FROM sucursal WHERE fiId = p_fiSucursalId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La sucursal no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF p_fiCategoriaId IS NULL OR NOT EXISTS (SELECT 1 FROM categoria WHERE fiId = p_fiCategoriaId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La categoría no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF p_fiPrioridadId IS NULL OR NOT EXISTS (SELECT 1 FROM prioridad WHERE fiId = p_fiPrioridadId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La prioridad no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF v_freq <= 0 OR v_veces <= 0 OR v_dur <= 0 THEN
    SELECT 400 AS fiCodigo, 'La frecuencia, veces al año y duración deben ser mayores a cero' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF p_fdProximaFecha IS NULL THEN SELECT 400 AS fiCodigo, 'La próxima fecha es obligatoria' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF p_fiDiasAnticipacion IS NULL OR p_fiDiasAnticipacion < 0 THEN
    SELECT 400 AS fiCodigo, 'Los días de anticipación no son válidos' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF p_fiUbicacionId IS NOT NULL AND p_fiUbicacionId > 0 AND NOT EXISTS (SELECT 1 FROM ubicacion WHERE fiId = p_fiUbicacionId AND fiSucursalId = p_fiSucursalId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La ubicación no es válida para la sucursal' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF p_fiActivoId IS NOT NULL AND p_fiActivoId > 0 AND NOT EXISTS (SELECT 1 FROM activo WHERE fiId = p_fiActivoId AND fiSucursalId = p_fiSucursalId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'El activo no es válido para la sucursal' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF p_fiTecnicoId IS NOT NULL AND p_fiTecnicoId > 0 AND NOT EXISTS (SELECT 1 FROM tecnico WHERE fiId = p_fiTecnicoId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'El técnico no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF p_fiProveedorId IS NOT NULL AND p_fiProveedorId > 0 AND NOT EXISTS (SELECT 1 FROM proveedor WHERE fiId = p_fiProveedorId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'El proveedor no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF (p_fiTecnicoId IS NOT NULL AND p_fiTecnicoId > 0) AND (p_fiProveedorId IS NOT NULL AND p_fiProveedorId > 0) THEN
    SELECT 400 AS fiCodigo, 'Indique técnico o proveedor, no ambos' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF IFNULL(p_fiId, 0) > 0 AND NOT EXISTS (SELECT 1 FROM planpreventivo WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El plan preventivo no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  START TRANSACTION;
  IF IFNULL(p_fiId, 0) <= 0 THEN
    INSERT INTO planpreventivo (
      fcNombre, fiActivoId, fiSucursalId, fiUbicacionId, fiCategoriaId, fiPrioridadId, fcDescripcion,
      fiFrecuenciaDias, fiVecesAnio, fiDuracionDias, fdFechaInicio, fiAnioPlan, fcPaquete,
      fdProximaFecha, fiDiasAnticipacion, fiTecnicoId, fiProveedorId, fiCreadoPor, fbActivo
    ) VALUES (
      TRIM(p_fcNombre), IF(p_fiActivoId IS NULL OR p_fiActivoId <= 0, NULL, p_fiActivoId), p_fiSucursalId,
      IF(p_fiUbicacionId IS NULL OR p_fiUbicacionId <= 0, NULL, p_fiUbicacionId), p_fiCategoriaId, p_fiPrioridadId,
      NULLIF(TRIM(p_fcDescripcion),''), v_freq, v_veces, v_dur, p_fdFechaInicio, p_fiAnioPlan, NULLIF(TRIM(p_fcPaquete),''),
      p_fdProximaFecha, p_fiDiasAnticipacion,
      IF(p_fiTecnicoId IS NULL OR p_fiTecnicoId <= 0, NULL, p_fiTecnicoId),
      IF(p_fiProveedorId IS NULL OR p_fiProveedorId <= 0, NULL, p_fiProveedorId), p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID();
    COMMIT;
    SELECT 201 AS fiCodigo, 'Plan preventivo creado correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('planpreventivo', v_id) AS fjData;
  ELSE
    UPDATE planpreventivo SET
      fcNombre = TRIM(p_fcNombre), fiActivoId = IF(p_fiActivoId IS NULL OR p_fiActivoId <= 0, NULL, p_fiActivoId),
      fiSucursalId = p_fiSucursalId, fiUbicacionId = IF(p_fiUbicacionId IS NULL OR p_fiUbicacionId <= 0, NULL, p_fiUbicacionId),
      fiCategoriaId = p_fiCategoriaId, fiPrioridadId = p_fiPrioridadId, fcDescripcion = NULLIF(TRIM(p_fcDescripcion),''),
      fiFrecuenciaDias = v_freq, fiVecesAnio = v_veces, fiDuracionDias = v_dur, fdFechaInicio = p_fdFechaInicio,
      fiAnioPlan = p_fiAnioPlan, fcPaquete = NULLIF(TRIM(p_fcPaquete),''), fdProximaFecha = p_fdProximaFecha,
      fiDiasAnticipacion = p_fiDiasAnticipacion,
      fiTecnicoId = IF(p_fiTecnicoId IS NULL OR p_fiTecnicoId <= 0, NULL, p_fiTecnicoId),
      fiProveedorId = IF(p_fiProveedorId IS NULL OR p_fiProveedorId <= 0, NULL, p_fiProveedorId),
      fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
    WHERE fiId = p_fiId;
    SET v_id = p_fiId; COMMIT;
    SELECT 200 AS fiCodigo, 'Plan preventivo actualizado correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('planpreventivo', v_id) AS fjData;
  END IF;
END$$

CREATE PROCEDURE sp_preventivo_fechas_ocupadas(IN p_fiAnio INT, IN p_fiSucursalId INT)
proc: BEGIN
  IF p_fiAnio IS NULL OR p_fiAnio < 2000 THEN
    SELECT 400 AS fiCodigo, 'El año no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('anio', p_fiAnio) AS fjData;
  SELECT e.fdFechaProgramada AS fdFecha, p.fiActivoId, p.fiTecnicoId, p.fiId AS fiPlanId, p.fcNombre
  FROM planpreventivoejecucion e
  JOIN planpreventivo p ON p.fiId = e.fiPlanId
  WHERE p.fbActivo = 1 AND YEAR(e.fdFechaProgramada) = p_fiAnio
    AND (p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR p.fiSucursalId = p_fiSucursalId)
  ORDER BY e.fdFechaProgramada, p.fiId;
END$$

CREATE PROCEDURE sp_preventivo_confirmar_anual(IN p_fjPlanes LONGTEXT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_n INT DEFAULT 0; DECLARE v_i INT DEFAULT 0; DECLARE v_j INT DEFAULT 0; DECLARE v_nf INT DEFAULT 0;
  DECLARE v_id INT; DECLARE v_nombre VARCHAR(150); DECLARE v_act INT; DECLARE v_suc INT; DECLARE v_ubi INT;
  DECLARE v_cat INT; DECLARE v_prio INT; DECLARE v_desc TEXT; DECLARE v_veces INT; DECLARE v_dur INT; DECLARE v_freq INT;
  DECLARE v_fi DATE; DECLARE v_anio INT; DECLARE v_pq VARCHAR(100); DECLARE v_tec INT; DECLARE v_prov INT; DECLARE v_ant INT;
  DECLARE v_fechas LONGTEXT; DECLARE v_fecha DATE; DECLARE v_primera DATE; DECLARE v_ids JSON DEFAULT JSON_ARRAY();
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al confirmar el calendario preventivo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  IF p_fjPlanes IS NULL OR TRIM(p_fjPlanes) = '' OR JSON_VALID(p_fjPlanes) = 0 THEN
    SELECT 400 AS fiCodigo, 'No se recibieron planes válidos' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF NOT EXISTS (SELECT 1 FROM usuario WHERE fiId = p_fiUsuarioId AND fbActivo = 1) THEN
    SELECT 401 AS fiCodigo, 'El usuario no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  SET v_n = IFNULL(JSON_LENGTH(p_fjPlanes), 0);
  IF v_n <= 0 THEN SELECT 400 AS fiCodigo, 'Agregue al menos un plan' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  START TRANSACTION;
  SET v_i = 0;
  WHILE v_i < v_n DO
    SET v_nombre = TRIM(IFNULL(JSON_UNQUOTE(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].n'))), ''));
    SET v_act = CAST(IFNULL(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].a')), 0) AS UNSIGNED);
    SET v_suc = CAST(IFNULL(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].s')), 0) AS UNSIGNED);
    SET v_ubi = CAST(IFNULL(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].u')), 0) AS UNSIGNED);
    SET v_cat = CAST(IFNULL(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].c')), 0) AS UNSIGNED);
    SET v_prio = CAST(IFNULL(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].p')), 0) AS UNSIGNED);
    SET v_desc = NULLIF(TRIM(IFNULL(JSON_UNQUOTE(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].d'))), '')), '');
    SET v_veces = CAST(IFNULL(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].v')), 1) AS UNSIGNED);
    SET v_dur = CAST(IFNULL(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].du')), 1) AS UNSIGNED);
    SET v_fi = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].fi'))) AS DATE);
    SET v_anio = CAST(IFNULL(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].an')), YEAR(v_fi)) AS UNSIGNED);
    SET v_pq = NULLIF(TRIM(IFNULL(JSON_UNQUOTE(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].pq'))), '')), '');
    SET v_tec = CAST(IFNULL(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].t')), 0) AS UNSIGNED);
    SET v_prov = CAST(IFNULL(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].pr')), 0) AS UNSIGNED);
    SET v_ant = CAST(IFNULL(JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].ant')), 7) AS UNSIGNED);
    SET v_fechas = JSON_EXTRACT(p_fjPlanes, CONCAT('$[', v_i, '].fechas'));
    IF v_nombre = '' OR v_nombre = 'null' OR v_suc <= 0 OR v_cat <= 0 OR v_prio <= 0 OR v_veces <= 0 OR v_dur <= 0 OR v_fi IS NULL
       OR v_fechas IS NULL OR JSON_LENGTH(v_fechas) <= 0 THEN
      ROLLBACK; SELECT 400 AS fiCodigo, CONCAT('Datos incompletos en el plan ', v_i + 1) AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    SET v_freq = GREATEST(1, FLOOR(365 / v_veces));
    SET v_primera = CAST(JSON_UNQUOTE(JSON_EXTRACT(v_fechas, '$[0]')) AS DATE);
    INSERT INTO planpreventivo (
      fcNombre, fiActivoId, fiSucursalId, fiUbicacionId, fiCategoriaId, fiPrioridadId, fcDescripcion,
      fiFrecuenciaDias, fiVecesAnio, fiDuracionDias, fdFechaInicio, fiAnioPlan, fcPaquete,
      fdProximaFecha, fiDiasAnticipacion, fiTecnicoId, fiProveedorId, fiCreadoPor, fbActivo
    ) VALUES (
      v_nombre, IF(v_act <= 0, NULL, v_act), v_suc, IF(v_ubi <= 0, NULL, v_ubi), v_cat, v_prio,
      IF(v_desc = 'null', NULL, v_desc), v_freq, v_veces, v_dur, v_fi, v_anio, IF(v_pq = 'null', NULL, v_pq),
      v_primera, IFNULL(v_ant, 7), IF(v_tec <= 0, NULL, v_tec), IF(v_prov <= 0, NULL, v_prov), p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID();
    SET v_ids = JSON_ARRAY_APPEND(v_ids, '$', v_id);
    SET v_nf = JSON_LENGTH(v_fechas); SET v_j = 0;
    WHILE v_j < v_nf DO
      SET v_fecha = CAST(JSON_UNQUOTE(JSON_EXTRACT(v_fechas, CONCAT('$[', v_j, ']'))) AS DATE);
      INSERT IGNORE INTO planpreventivoejecucion (fiPlanId, fdFechaProgramada, fiTicketId, fdGenerado)
      VALUES (v_id, v_fecha, NULL, NULL);
      SET v_j = v_j + 1;
    END WHILE;
    SET v_i = v_i + 1;
  END WHILE;
  COMMIT;
  SELECT 201 AS fiCodigo, CONCAT('Se confirmaron ', v_n, ' plan(es) preventivo(s) del año') AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('cantidad', v_n, 'planpreventivo', v_ids) AS fjData;
END$$

CREATE PROCEDURE sp_preventivo_generar_tickets(IN p_fdHoy DATE, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_hoy DATE; DECLARE v_usuarioId INT; DECLARE v_tipoPrevId INT; DECLARE v_prefijo VARCHAR(20) DEFAULT 'TK';
  DECLARE v_diasReinc INT DEFAULT 90; DECLARE v_creados INT DEFAULT 0; DECLARE done INT DEFAULT 0;
  DECLARE v_planId INT; DECLARE v_ejecId INT; DECLARE v_nombre VARCHAR(150); DECLARE v_desc TEXT;
  DECLARE v_sucId INT; DECLARE v_ubiId INT; DECLARE v_actId INT; DECLARE v_catId INT; DECLARE v_prioId INT;
  DECLARE v_prox DATE; DECLARE v_antic INT; DECLARE v_freq INT; DECLARE v_tecId INT; DECLARE v_prov INT;
  DECLARE v_ticketId INT; DECLARE v_anio INT; DECLARE v_ult INT; DECLARE v_numero VARCHAR(30);
  DECLARE v_estadoId INT; DECLARE v_estadoFinal INT; DECLARE v_requiereAprob TINYINT;
  DECLARE v_horasResp INT; DECLARE v_horasSol INT; DECLARE v_limResp DATETIME; DECLARE v_limSol DATETIME;
  DECLARE v_reincId INT; DECLARE v_solNombre VARCHAR(150); DECLARE v_cargo VARCHAR(100);
  DECLARE v_correo VARCHAR(150); DECLARE v_tel VARCHAR(40); DECLARE v_asignadoId INT; DECLARE v_tieneResp TINYINT;
  DECLARE v_idsJson TEXT DEFAULT '[]'; DECLARE v_next DATE;
  DECLARE cur CURSOR FOR
    SELECT d.fiPlanId, d.fiEjecucionId, d.fcNombre, d.fcDescripcion, d.fiSucursalId, d.fiUbicacionId, d.fiActivoId,
           d.fiCategoriaId, d.fiPrioridadId, d.fdFecha, d.fiDiasAnticipacion, d.fiFrecuenciaDias, d.fiTecnicoId, d.fiProveedorId
    FROM tmp_prev_due d ORDER BY d.fdFecha, d.fiPlanId;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al generar tickets preventivos' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  SET v_hoy = IFNULL(p_fdHoy, CURDATE()); SET v_usuarioId = IFNULL(NULLIF(p_fiUsuarioId, 0), 1);
  IF NOT EXISTS (SELECT 1 FROM usuario WHERE fiId = v_usuarioId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'El usuario ejecutor no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  SET v_tipoPrevId = (SELECT fiId FROM tipomantenimiento WHERE fcCodigo = 'PREVENTIVO' AND fbActivo = 1 LIMIT 1);
  IF v_tipoPrevId IS NULL THEN SELECT 500 AS fiCodigo, 'No está configurado el tipo Preventivo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  SET v_prefijo = IFNULL((SELECT NULLIF(TRIM(fcValor),'') FROM parametro WHERE fcClave = 'PREFIJO_TICKET' AND fbActivo = 1 LIMIT 1), 'TK');
  SET v_diasReinc = IFNULL((SELECT CAST(NULLIF(TRIM(fcValor),'') AS UNSIGNED) FROM parametro WHERE fcClave = 'DIAS_REINCIDENCIA' AND fbActivo = 1 LIMIT 1), 90);
  SET v_requiereAprob = (SELECT fbRequiereAprobacion FROM tipomantenimiento WHERE fiId = v_tipoPrevId);
  SET v_estadoId = (SELECT fiId FROM estado WHERE fcCodigo = IF(IFNULL(v_requiereAprob, 1) = 0, 'ASIGNADO', 'RECIBIDO') AND fbActivo = 1 LIMIT 1);
  SET v_asignadoId = (SELECT fiId FROM estado WHERE fcCodigo = 'ASIGNADO' AND fbActivo = 1 LIMIT 1);
  IF v_estadoId IS NULL THEN SELECT 500 AS fiCodigo, 'No está configurado el estado inicial del ticket' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  SELECT fcNombre, fcCargo, fcCorreo, fcTelefono INTO v_solNombre, v_cargo, v_correo, v_tel FROM usuario WHERE fiId = v_usuarioId;
  DROP TEMPORARY TABLE IF EXISTS tmp_prev_tickets;
  CREATE TEMPORARY TABLE tmp_prev_tickets (fiTicketId INT NOT NULL PRIMARY KEY) ENGINE=MEMORY;
  DROP TEMPORARY TABLE IF EXISTS tmp_prev_due;
  CREATE TEMPORARY TABLE tmp_prev_due (
    fiPlanId INT NOT NULL, fiEjecucionId INT NULL, fcNombre VARCHAR(150) NOT NULL, fcDescripcion TEXT NULL,
    fiSucursalId INT NOT NULL, fiUbicacionId INT NULL, fiActivoId INT NULL, fiCategoriaId INT NOT NULL, fiPrioridadId INT NOT NULL,
    fdFecha DATE NOT NULL, fiDiasAnticipacion INT NOT NULL, fiFrecuenciaDias INT NOT NULL, fiTecnicoId INT NULL, fiProveedorId INT NULL,
    PRIMARY KEY (fiPlanId, fdFecha)
  ) ENGINE=MEMORY;
  INSERT IGNORE INTO tmp_prev_due
  SELECT p.fiId, e.fiId, p.fcNombre, p.fcDescripcion, p.fiSucursalId, p.fiUbicacionId, p.fiActivoId,
         p.fiCategoriaId, p.fiPrioridadId, e.fdFechaProgramada, p.fiDiasAnticipacion, p.fiFrecuenciaDias, p.fiTecnicoId, p.fiProveedorId
  FROM planpreventivo p
  INNER JOIN planpreventivoejecucion e ON e.fiPlanId = p.fiId AND e.fiTicketId IS NULL
  WHERE p.fbActivo = 1 AND DATE_SUB(e.fdFechaProgramada, INTERVAL p.fiDiasAnticipacion DAY) <= v_hoy;
  INSERT IGNORE INTO tmp_prev_due
  SELECT p.fiId, NULL, p.fcNombre, p.fcDescripcion, p.fiSucursalId, p.fiUbicacionId, p.fiActivoId,
         p.fiCategoriaId, p.fiPrioridadId, p.fdProximaFecha, p.fiDiasAnticipacion, p.fiFrecuenciaDias, p.fiTecnicoId, p.fiProveedorId
  FROM planpreventivo p
  WHERE p.fbActivo = 1 AND p.fiFrecuenciaDias > 0
    AND DATE_SUB(p.fdProximaFecha, INTERVAL p.fiDiasAnticipacion DAY) <= v_hoy
    AND NOT EXISTS (SELECT 1 FROM planpreventivoejecucion e WHERE e.fiPlanId = p.fiId AND e.fiTicketId IS NULL)
    AND NOT EXISTS (SELECT 1 FROM planpreventivoejecucion e2 WHERE e2.fiPlanId = p.fiId AND e2.fdFechaProgramada = p.fdProximaFecha);
  START TRANSACTION;
  OPEN cur;
  gen_loop: LOOP
    FETCH cur INTO v_planId, v_ejecId, v_nombre, v_desc, v_sucId, v_ubiId, v_actId, v_catId, v_prioId, v_prox, v_antic, v_freq, v_tecId, v_prov;
    IF done = 1 THEN LEAVE gen_loop; END IF;
    SELECT fiId INTO v_planId FROM planpreventivo WHERE fiId = v_planId FOR UPDATE;
    IF v_ejecId IS NOT NULL AND EXISTS (SELECT 1 FROM planpreventivoejecucion WHERE fiId = v_ejecId AND fiTicketId IS NOT NULL) THEN ITERATE gen_loop; END IF;
    IF v_ejecId IS NULL AND EXISTS (SELECT 1 FROM planpreventivoejecucion WHERE fiPlanId = v_planId AND fdFechaProgramada = v_prox) THEN ITERATE gen_loop; END IF;
    SET v_tieneResp = IF((v_tecId IS NOT NULL AND v_tecId > 0) OR (v_prov IS NOT NULL AND v_prov > 0), 1, 0);
    SET v_estadoFinal = IF(v_tieneResp = 1 AND v_asignadoId IS NOT NULL, v_asignadoId, v_estadoId);
    SET v_horasResp = (SELECT fiHorasRespuesta FROM prioridad WHERE fiId = v_prioId);
    SET v_horasSol = (SELECT fiHorasSolucion FROM prioridad WHERE fiId = v_prioId);
    SET v_limResp = DATE_ADD(NOW(), INTERVAL IFNULL(v_horasResp, 24) HOUR);
    SET v_limSol = DATE_ADD(NOW(), INTERVAL IFNULL(v_horasSol, 72) HOUR);
    SET v_anio = YEAR(NOW()); SET v_reincId = NULL;
    IF v_actId IS NOT NULL AND v_actId > 0 THEN
      SET v_reincId = (SELECT t.fiId FROM ticket t WHERE t.fiActivoId = v_actId AND t.fiCategoriaId = v_catId AND t.fbActivo = 1
        AND t.fdFechaIngreso >= DATE_SUB(NOW(), INTERVAL v_diasReinc DAY) ORDER BY t.fdFechaIngreso DESC LIMIT 1);
    END IF;
    INSERT INTO ticketsecuencia (fiAnio, fiUltimo) VALUES (v_anio, 0) ON DUPLICATE KEY UPDATE fiAnio = fiAnio;
    SELECT fiUltimo INTO v_ult FROM ticketsecuencia WHERE fiAnio = v_anio FOR UPDATE;
    SET v_ult = IFNULL(v_ult, 0) + 1; UPDATE ticketsecuencia SET fiUltimo = v_ult WHERE fiAnio = v_anio;
    SET v_numero = CONCAT(v_prefijo, '-', v_anio, '-', LPAD(v_ult, 6, '0'));
    INSERT INTO ticket (
      fcNumero, fdFechaIngreso, fiSolicitanteId, fcSolicitanteNombre, fcCargo, fcCorreo, fcTelefono,
      fiSucursalId, fiUbicacionId, fcUbicacionDetalle, fiActivoId, fiTipoMantenimientoId, fiCategoriaId, fiPrioridadId,
      fcDescripcion, fdFechaSugerida, fiEstadoId, fbReincidencia, fiTicketReincidenteId, fdLimiteRespuesta, fdLimiteSolucion,
      fcTipoResponsable, fiTecnicoId, fiProveedorId, fdFechaProgramada, fiCreadoPor, fbActivo
    ) VALUES (
      v_numero, NOW(), v_usuarioId, v_solNombre, v_cargo, v_correo, v_tel, v_sucId,
      IF(v_ubiId IS NULL OR v_ubiId <= 0, NULL, v_ubiId), NULL, IF(v_actId IS NULL OR v_actId <= 0, NULL, v_actId),
      v_tipoPrevId, v_catId, v_prioId,
      CONCAT('Preventivo: ', v_nombre, IF(IFNULL(TRIM(v_desc),'') = '', '', CONCAT(' — ', v_desc))),
      TIMESTAMP(v_prox), v_estadoFinal, IF(v_reincId IS NULL, 0, 1), v_reincId, v_limResp, v_limSol,
      IF(v_tecId IS NOT NULL AND v_tecId > 0, 'INTERNO', IF(v_prov IS NOT NULL AND v_prov > 0, 'PROVEEDOR', NULL)),
      IF(v_tecId IS NOT NULL AND v_tecId > 0, v_tecId, NULL), IF(v_prov IS NOT NULL AND v_prov > 0, v_prov, NULL),
      TIMESTAMP(v_prox), v_usuarioId, 1);
    SET v_ticketId = LAST_INSERT_ID();
    INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
    VALUES (v_ticketId, NULL, v_estadoFinal, CONCAT('Ticket preventivo generado desde plan #', v_planId), v_usuarioId, NOW());
    IF v_ejecId IS NOT NULL THEN
      UPDATE planpreventivoejecucion SET fiTicketId = v_ticketId, fdGenerado = NOW() WHERE fiId = v_ejecId;
    ELSE
      INSERT INTO planpreventivoejecucion (fiPlanId, fdFechaProgramada, fiTicketId, fdGenerado) VALUES (v_planId, v_prox, v_ticketId, NOW());
    END IF;
    SET v_next = (SELECT MIN(e.fdFechaProgramada) FROM planpreventivoejecucion e WHERE e.fiPlanId = v_planId AND e.fiTicketId IS NULL AND e.fdFechaProgramada > v_prox);
    UPDATE planpreventivo SET fdProximaFecha = IFNULL(v_next, DATE_ADD(v_prox, INTERVAL v_freq DAY)), fdModificado = NOW(), fiModificadoPor = v_usuarioId WHERE fiId = v_planId;
    INSERT INTO tmp_prev_tickets (fiTicketId) VALUES (v_ticketId);
    SET v_creados = v_creados + 1;
  END LOOP;
  CLOSE cur;
  SET v_idsJson = IFNULL((SELECT CONCAT('[', GROUP_CONCAT(fiTicketId ORDER BY fiTicketId SEPARATOR ','), ']') FROM tmp_prev_tickets), '[]');
  COMMIT;
  SELECT 200 AS fiCodigo, IF(v_creados = 0, 'No hay planes pendientes de generar', CONCAT('Se generaron ', v_creados, ' ticket(s) preventivo(s)')) AS fcMensaje,
         1 AS fbSucces, CONCAT('{"cantidad":', v_creados, ',"tickets":', IFNULL(v_idsJson, '[]'), '}') AS fjData;
  DROP TEMPORARY TABLE IF EXISTS tmp_prev_tickets;
  DROP TEMPORARY TABLE IF EXISTS tmp_prev_due;
END$$

DELIMITER ;
