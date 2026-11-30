-- 155: solicitudes propias del módulo Montacargas (NO son tickets de Mantenimiento) y rol revisor.
-- * Tablas: montacargasestado (catálogo), montacargassecuencia (correlativo anual), montacargassolicitud (una por registro con falla),
--   montacargassolicitudestado (bitácora de cambios de estado).
-- * SP: sp_montacargas_estado_listar / solicitud_crear / solicitud_listar / solicitud_obtener / solicitud_por_registro / solicitud_estado.
--   sp_montacargas_registro_listar se recrea para traer también la solicitud del registro.
-- * Pantalla MONTACARGAS_REVISION ("Montacargas · solicitudes") y rol MONTACARGAS_REVISOR (MONTACARGAS + MONTACARGAS_REVISION). También ADMIN.
--   NO se asigna a MANTENIMIENTO, JEFATURA ni GERENCIA.
-- * Las fotos de los registros se guardan en la tabla adjunto con fcEntidad = 'MONTACARGAS' (sp_adjunto_guardar no valida la entidad): no hay cambios de esquema.
-- Respuesta estándar fiCodigo/fcMensaje/fbSucces/fjData. Sin tablas temporales. Idempotente.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/155_montacargas_solicitudes.sql
SET NAMES utf8mb4;

-- ================= Tablas =================

CREATE TABLE IF NOT EXISTS montacargasestado (
  fiId INT NOT NULL AUTO_INCREMENT,
  fcCodigo VARCHAR(20) NOT NULL,
  fcNombre VARCHAR(60) NOT NULL,
  fcColor VARCHAR(9) NOT NULL DEFAULT '#6c757d',
  fiOrden INT NOT NULL DEFAULT 0,
  fbFinal TINYINT(1) NOT NULL DEFAULT 0 COMMENT '1 = la solicitud ya no cambia de estado',
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fiCreadoPor INT NULL,
  fdModificado DATETIME NULL,
  fiModificadoPor INT NULL,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_mcestado_codigo (fcCodigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT IGNORE INTO montacargasestado (fcCodigo, fcNombre, fcColor, fiOrden, fbFinal) VALUES
  ('PENDIENTE',   'Pendiente',   '#d97706', 1, 0),
  ('EN_REVISION', 'En revisión', '#2563eb', 2, 0),
  ('EN_TALLER',   'En taller',   '#7c3aed', 3, 0),
  ('RESUELTA',    'Resuelta',    '#16a34a', 4, 1),
  ('RECHAZADA',   'Rechazada',   '#dc2626', 5, 1);

CREATE TABLE IF NOT EXISTS montacargassecuencia (
  fiAnio INT NOT NULL,
  fiUltimo INT NOT NULL DEFAULT 0,
  PRIMARY KEY (fiAnio)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS montacargassolicitud (
  fiId INT NOT NULL AUTO_INCREMENT,
  fcNumero VARCHAR(20) NOT NULL COMMENT 'MC-AAAA-000001',
  fiRegistroId INT NOT NULL COMMENT 'Registro que reportó la falla (una solicitud por registro)',
  fiMontacargasId INT NOT NULL,
  fiEstadoId INT NOT NULL,
  fcPrioridad VARCHAR(20) NOT NULL COMMENT 'CRITICA, ALTA, MEDIA, BAJA',
  fcMotivo VARCHAR(300) NOT NULL,
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fiCreadoPor INT NULL,
  fiRevisadoPor INT NULL COMMENT 'Último revisor que cambió el estado',
  fdRevisado DATETIME NULL,
  fdModificado DATETIME NULL,
  fiModificadoPor INT NULL,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_mcsolicitud_numero (fcNumero),
  UNIQUE KEY uk_mcsolicitud_registro (fiRegistroId),
  KEY ix_mcsolicitud_montacargas (fiMontacargasId),
  KEY ix_mcsolicitud_estado (fiEstadoId),
  KEY ix_mcsolicitud_creado (fdCreado),
  CONSTRAINT fk_mcsolicitud_registro FOREIGN KEY (fiRegistroId) REFERENCES montacargasregistro (fiId),
  CONSTRAINT fk_mcsolicitud_montacargas FOREIGN KEY (fiMontacargasId) REFERENCES montacargas (fiId),
  CONSTRAINT fk_mcsolicitud_estado FOREIGN KEY (fiEstadoId) REFERENCES montacargasestado (fiId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS montacargassolicitudestado (
  fiId INT NOT NULL AUTO_INCREMENT,
  fiSolicitudId INT NOT NULL,
  fiEstadoAnteriorId INT NULL,
  fiEstadoId INT NOT NULL,
  fcComentario VARCHAR(500) NULL,
  fiUsuarioId INT NULL,
  fdFecha DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (fiId),
  KEY ix_mcsolest_solicitud (fiSolicitudId, fdFecha),
  CONSTRAINT fk_mcsolest_solicitud FOREIGN KEY (fiSolicitudId) REFERENCES montacargassolicitud (fiId),
  CONSTRAINT fk_mcsolest_anterior FOREIGN KEY (fiEstadoAnteriorId) REFERENCES montacargasestado (fiId),
  CONSTRAINT fk_mcsolest_estado FOREIGN KEY (fiEstadoId) REFERENCES montacargasestado (fiId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ================= Pantalla y rol =================

INSERT IGNORE INTO pantalla (fcCodigo, fcNombre, fcDescripcion, fiOrden, fbActivo) VALUES
  ('MONTACARGAS_REVISION', 'Montacargas · solicitudes', 'Revisar las solicitudes de montacargas y cambiar su estado', 62, 1);

INSERT INTO rol (fcCodigo, fcNombre, fcDescripcion, fbActivo)
SELECT 'MONTACARGAS_REVISOR', 'Revisor de montacargas', 'Módulo de montacargas y revisión de sus solicitudes', 1
FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM rol WHERE fcCodigo = 'MONTACARGAS_REVISOR');

INSERT INTO rolpermiso (fiRolId, fiPantallaId)
SELECT r.fiId, p.fiId
FROM rol r
CROSS JOIN pantalla p
WHERE r.fcCodigo = 'MONTACARGAS_REVISOR' AND p.fcCodigo IN ('MONTACARGAS', 'MONTACARGAS_REVISION')
  AND NOT EXISTS (SELECT 1 FROM rolpermiso rp WHERE rp.fiRolId = r.fiId AND rp.fiPantallaId = p.fiId);

INSERT INTO rolpermiso (fiRolId, fiPantallaId)
SELECT r.fiId, p.fiId
FROM rol r
CROSS JOIN pantalla p
WHERE r.fcCodigo = 'ADMIN' AND p.fcCodigo = 'MONTACARGAS_REVISION'
  AND NOT EXISTS (SELECT 1 FROM rolpermiso rp WHERE rp.fiRolId = r.fiId AND rp.fiPantallaId = p.fiId);

-- ================= Procedimientos =================

DROP PROCEDURE IF EXISTS sp_montacargas_estado_listar;
DROP PROCEDURE IF EXISTS sp_montacargas_solicitud_crear;
DROP PROCEDURE IF EXISTS sp_montacargas_solicitud_listar;
DROP PROCEDURE IF EXISTS sp_montacargas_solicitud_obtener;
DROP PROCEDURE IF EXISTS sp_montacargas_solicitud_por_registro;
DROP PROCEDURE IF EXISTS sp_montacargas_solicitud_estado;
DROP PROCEDURE IF EXISTS sp_montacargas_registro_listar;

DELIMITER $$

CREATE PROCEDURE sp_montacargas_estado_listar()
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT fiId, fcCodigo, fcNombre, fcColor, fiOrden, fbFinal
  FROM montacargasestado WHERE fbActivo = 1
  ORDER BY fiOrden, fcNombre;
END$$

-- Crea la solicitud de un registro con falla. Idempotente: si el registro ya tiene solicitud devuelve la existente (creada = 0).
CREATE PROCEDURE sp_montacargas_solicitud_crear(
  IN p_fiRegistroId INT, IN p_fcPrioridad VARCHAR(20), IN p_fcMotivo VARCHAR(300), IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_mc INT;
  DECLARE v_id INT;
  DECLARE v_num VARCHAR(20);
  DECLARE v_estado INT;
  DECLARE v_anio INT;
  DECLARE v_ult INT;
  DECLARE v_pri VARCHAR(20);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al crear la solicitud de montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SET v_pri = UPPER(TRIM(IFNULL(p_fcPrioridad, '')));
  IF v_pri NOT IN ('CRITICA', 'ALTA', 'MEDIA', 'BAJA') THEN
    SELECT 400 AS fiCodigo, 'La prioridad de la solicitud no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF TRIM(IFNULL(p_fcMotivo, '')) = '' THEN
    SELECT 400 AS fiCodigo, 'El motivo de la solicitud es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM usuario WHERE fiId = p_fiUsuarioId AND fbActivo = 1) THEN
    SELECT 401 AS fiCodigo, 'El usuario no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;

  -- Se bloquea el registro: dos intentos sobre el mismo registro se atienden uno tras otro.
  SELECT fiMontacargasId INTO v_mc FROM montacargasregistro WHERE fiId = p_fiRegistroId FOR UPDATE;
  IF v_mc IS NULL THEN
    ROLLBACK;
    SELECT 404 AS fiCodigo, 'El registro de montacargas no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT fiId, fcNumero INTO v_id, v_num FROM montacargassolicitud WHERE fiRegistroId = p_fiRegistroId;
  IF v_id IS NOT NULL THEN
    ROLLBACK;
    SELECT 200 AS fiCodigo, 'El registro ya tenía una solicitud' AS fcMensaje, 1 AS fbSucces,
           JSON_OBJECT('solicitud', v_id, 'numero', v_num, 'creada', 0) AS fjData;
    LEAVE proc;
  END IF;

  SELECT fiId INTO v_estado FROM montacargasestado WHERE fcCodigo = 'PENDIENTE' AND fbActivo = 1;
  IF v_estado IS NULL THEN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'No existe el estado PENDIENTE de solicitudes de montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SET v_anio = YEAR(NOW());
  INSERT INTO montacargassecuencia (fiAnio, fiUltimo) VALUES (v_anio, 0) ON DUPLICATE KEY UPDATE fiAnio = fiAnio;
  SELECT fiUltimo INTO v_ult FROM montacargassecuencia WHERE fiAnio = v_anio FOR UPDATE;
  SET v_ult = IFNULL(v_ult, 0) + 1;
  UPDATE montacargassecuencia SET fiUltimo = v_ult WHERE fiAnio = v_anio;
  SET v_num = CONCAT('MC-', v_anio, '-', LPAD(v_ult, 6, '0'));

  INSERT INTO montacargassolicitud (fcNumero, fiRegistroId, fiMontacargasId, fiEstadoId, fcPrioridad, fcMotivo, fiCreadoPor, fbActivo)
  VALUES (v_num, p_fiRegistroId, v_mc, v_estado, v_pri, TRIM(p_fcMotivo), p_fiUsuarioId, 1);
  SET v_id = LAST_INSERT_ID();

  INSERT INTO montacargassolicitudestado (fiSolicitudId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId)
  VALUES (v_id, NULL, v_estado, 'Solicitud creada al guardar el registro', p_fiUsuarioId);

  COMMIT;
  SELECT 201 AS fiCodigo, 'Solicitud creada correctamente' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('solicitud', v_id, 'numero', v_num, 'creada', 1) AS fjData;
END$$

-- p_fiUsuarioId: si viene, solo las solicitudes de los registros de ese usuario (operador sin permiso de revisión).
CREATE PROCEDURE sp_montacargas_solicitud_listar(
  IN p_fiEstadoId INT, IN p_fiSucursalId INT, IN p_fiMontacargasId INT,
  IN p_fdDesde DATE, IN p_fdHasta DATE, IN p_fiUsuarioId INT)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT s.fiId, s.fcNumero, s.fiRegistroId, s.fiMontacargasId,
         m.fcCodigo AS fcMontacargasCodigo, m.fcNombre AS fcMontacargasNombre,
         r.fiSucursalId, su.fcNombre AS fcSucursalNombre,
         r.fcTipo, r.fdFecha AS fdFechaRegistro, r.fiUsuarioId AS fiOperadorId, uo.fcNombre AS fcOperadorNombre,
         s.fcPrioridad, s.fcMotivo, s.fiEstadoId, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre,
         e.fcColor AS fcEstadoColor, e.fbFinal AS fbEstadoFinal,
         s.fdCreado, s.fiRevisadoPor, ur.fcNombre AS fcRevisadoPorNombre, s.fdRevisado
  FROM montacargassolicitud s
  JOIN montacargasestado e ON e.fiId = s.fiEstadoId
  JOIN montacargasregistro r ON r.fiId = s.fiRegistroId
  JOIN montacargas m ON m.fiId = s.fiMontacargasId
  JOIN sucursal su ON su.fiId = r.fiSucursalId
  JOIN usuario uo ON uo.fiId = r.fiUsuarioId
  LEFT JOIN usuario ur ON ur.fiId = s.fiRevisadoPor
  WHERE s.fbActivo = 1
    AND (IFNULL(p_fiEstadoId, 0) <= 0 OR s.fiEstadoId = p_fiEstadoId)
    AND (IFNULL(p_fiSucursalId, 0) <= 0 OR r.fiSucursalId = p_fiSucursalId)
    AND (IFNULL(p_fiMontacargasId, 0) <= 0 OR s.fiMontacargasId = p_fiMontacargasId)
    AND (p_fdDesde IS NULL OR s.fdCreado >= p_fdDesde)
    AND (p_fdHasta IS NULL OR s.fdCreado < p_fdHasta + INTERVAL 1 DAY)
    AND (IFNULL(p_fiUsuarioId, 0) <= 0 OR r.fiUsuarioId = p_fiUsuarioId)
  ORDER BY s.fdCreado DESC, s.fiId DESC
  LIMIT 2000;
END$$

-- 2.º result set: la solicitud (una fila). 3.º: bitácora de estados (más reciente primero).
CREATE PROCEDURE sp_montacargas_solicitud_obtener(IN p_fiId INT)
proc: BEGIN
  IF NOT EXISTS (SELECT 1 FROM montacargassolicitud WHERE fiId = p_fiId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'La solicitud no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT s.fiId, s.fcNumero, s.fiRegistroId, s.fiMontacargasId,
         m.fcCodigo AS fcMontacargasCodigo, m.fcNombre AS fcMontacargasNombre,
         r.fiSucursalId, su.fcNombre AS fcSucursalNombre,
         r.fcTipo, r.fdFecha AS fdFechaRegistro, r.fiUsuarioId AS fiOperadorId, uo.fcNombre AS fcOperadorNombre,
         s.fcPrioridad, s.fcMotivo, s.fiEstadoId, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre,
         e.fcColor AS fcEstadoColor, e.fbFinal AS fbEstadoFinal,
         s.fdCreado, s.fiRevisadoPor, ur.fcNombre AS fcRevisadoPorNombre, s.fdRevisado
  FROM montacargassolicitud s
  JOIN montacargasestado e ON e.fiId = s.fiEstadoId
  JOIN montacargasregistro r ON r.fiId = s.fiRegistroId
  JOIN montacargas m ON m.fiId = s.fiMontacargasId
  JOIN sucursal su ON su.fiId = r.fiSucursalId
  JOIN usuario uo ON uo.fiId = r.fiUsuarioId
  LEFT JOIN usuario ur ON ur.fiId = s.fiRevisadoPor
  WHERE s.fiId = p_fiId;
  SELECT b.fiId, b.fiEstadoAnteriorId, ea.fcNombre AS fcEstadoAnteriorNombre,
         b.fiEstadoId, en.fcNombre AS fcEstadoNombre, en.fcColor AS fcEstadoColor,
         b.fcComentario, b.fiUsuarioId, u.fcNombre AS fcUsuarioNombre, b.fdFecha
  FROM montacargassolicitudestado b
  JOIN montacargasestado en ON en.fiId = b.fiEstadoId
  LEFT JOIN montacargasestado ea ON ea.fiId = b.fiEstadoAnteriorId
  LEFT JOIN usuario u ON u.fiId = b.fiUsuarioId
  WHERE b.fiSolicitudId = p_fiId
  ORDER BY b.fdFecha DESC, b.fiId DESC;
END$$

-- Solicitud de un registro (puede no tener: el 2.º result set viene vacío).
CREATE PROCEDURE sp_montacargas_solicitud_por_registro(IN p_fiRegistroId INT)
proc: BEGIN
  IF NOT EXISTS (SELECT 1 FROM montacargasregistro WHERE fiId = p_fiRegistroId) THEN
    SELECT 404 AS fiCodigo, 'El registro no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT s.fiId, s.fcNumero, s.fiRegistroId, s.fiMontacargasId,
         m.fcCodigo AS fcMontacargasCodigo, m.fcNombre AS fcMontacargasNombre,
         r.fiSucursalId, su.fcNombre AS fcSucursalNombre,
         r.fcTipo, r.fdFecha AS fdFechaRegistro, r.fiUsuarioId AS fiOperadorId, uo.fcNombre AS fcOperadorNombre,
         s.fcPrioridad, s.fcMotivo, s.fiEstadoId, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre,
         e.fcColor AS fcEstadoColor, e.fbFinal AS fbEstadoFinal,
         s.fdCreado, s.fiRevisadoPor, ur.fcNombre AS fcRevisadoPorNombre, s.fdRevisado
  FROM montacargassolicitud s
  JOIN montacargasestado e ON e.fiId = s.fiEstadoId
  JOIN montacargasregistro r ON r.fiId = s.fiRegistroId
  JOIN montacargas m ON m.fiId = s.fiMontacargasId
  JOIN sucursal su ON su.fiId = r.fiSucursalId
  JOIN usuario uo ON uo.fiId = r.fiUsuarioId
  LEFT JOIN usuario ur ON ur.fiId = s.fiRevisadoPor
  WHERE s.fiRegistroId = p_fiRegistroId AND s.fbActivo = 1;
END$$

-- Cambia el estado. Transiciones: PENDIENTE→EN_REVISION|RECHAZADA; EN_REVISION→EN_TALLER|RESUELTA|RECHAZADA; EN_TALLER→RESUELTA.
-- Comentario obligatorio en RESUELTA y RECHAZADA. La fila se bloquea (FOR UPDATE) para que dos revisores no pisen el cambio.
CREATE PROCEDURE sp_montacargas_solicitud_estado(
  IN p_fiId INT, IN p_fcEstado VARCHAR(20), IN p_fcComentario VARCHAR(500), IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_actualId INT;
  DECLARE v_actual VARCHAR(20);
  DECLARE v_nuevoId INT;
  DECLARE v_nuevoNombre VARCHAR(60);
  DECLARE v_nuevo VARCHAR(20);
  DECLARE v_com VARCHAR(500);
  DECLARE v_ok TINYINT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al cambiar el estado de la solicitud' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SET v_nuevo = UPPER(TRIM(IFNULL(p_fcEstado, '')));
  SET v_com = NULLIF(TRIM(IFNULL(p_fcComentario, '')), '');

  IF NOT EXISTS (SELECT 1 FROM usuario WHERE fiId = p_fiUsuarioId AND fbActivo = 1) THEN
    SELECT 401 AS fiCodigo, 'El usuario no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT fiId, fcNombre INTO v_nuevoId, v_nuevoNombre FROM montacargasestado WHERE fcCodigo = v_nuevo AND fbActivo = 1;
  IF v_nuevoId IS NULL THEN
    SELECT 400 AS fiCodigo, 'El estado no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_nuevo IN ('RESUELTA', 'RECHAZADA') AND v_com IS NULL THEN
    SELECT 400 AS fiCodigo, 'El comentario es obligatorio al resolver o rechazar la solicitud' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;

  SELECT fiEstadoId INTO v_actualId FROM montacargassolicitud WHERE fiId = p_fiId AND fbActivo = 1 FOR UPDATE;
  IF v_actualId IS NULL THEN
    ROLLBACK;
    SELECT 404 AS fiCodigo, 'La solicitud no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT fcCodigo INTO v_actual FROM montacargasestado WHERE fiId = v_actualId;

  SET v_ok = CASE
    WHEN v_actual = 'PENDIENTE' AND v_nuevo IN ('EN_REVISION', 'RECHAZADA') THEN 1
    WHEN v_actual = 'EN_REVISION' AND v_nuevo IN ('EN_TALLER', 'RESUELTA', 'RECHAZADA') THEN 1
    WHEN v_actual = 'EN_TALLER' AND v_nuevo = 'RESUELTA' THEN 1
    ELSE 0 END;
  IF v_ok = 0 THEN
    ROLLBACK;
    SELECT 409 AS fiCodigo, CONCAT('No se puede pasar la solicitud de ', v_actual, ' a ', v_nuevo) AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  UPDATE montacargassolicitud
     SET fiEstadoId = v_nuevoId, fiRevisadoPor = p_fiUsuarioId, fdRevisado = NOW(),
         fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
   WHERE fiId = p_fiId;
  INSERT INTO montacargassolicitudestado (fiSolicitudId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId)
  VALUES (p_fiId, v_actualId, v_nuevoId, v_com, p_fiUsuarioId);

  COMMIT;
  SELECT 200 AS fiCodigo, CONCAT('Solicitud en estado: ', v_nuevoNombre) AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('solicitud', p_fiId, 'estado', v_nuevo) AS fjData;
END$$

-- Igual que la versión de la mig 107 + la solicitud del registro (fiSolicitudId, fcSolicitudNumero, estado y color).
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
         (SELECT COUNT(*) FROM montacargasregistrodetalle x WHERE x.fiRegistroId = r.fiId AND x.fcValor = 'MALO') AS fiMalos,
         so.fiId AS fiSolicitudId, so.fcNumero AS fcSolicitudNumero,
         se.fcNombre AS fcSolicitudEstado, se.fcColor AS fcSolicitudColor
  FROM montacargasregistro r
  JOIN montacargas m ON m.fiId = r.fiMontacargasId
  JOIN sucursal s ON s.fiId = r.fiSucursalId
  JOIN usuario u ON u.fiId = r.fiUsuarioId
  LEFT JOIN montacargasopcion c ON c.fiId = r.fiCondicionId
  LEFT JOIN sucursal d ON d.fiId = r.fiSucursalDestinoId
  LEFT JOIN ticket t ON t.fiId = r.fiTicketId
  LEFT JOIN montacargassolicitud so ON so.fiRegistroId = r.fiId AND so.fbActivo = 1
  LEFT JOIN montacargasestado se ON se.fiId = so.fiEstadoId
  WHERE (p_fdDesde IS NULL OR r.fdFecha >= p_fdDesde)
    AND (p_fdHasta IS NULL OR r.fdFecha < p_fdHasta + INTERVAL 1 DAY)
    AND (IFNULL(p_fiSucursalId,0) <= 0 OR r.fiSucursalId = p_fiSucursalId)
    AND (IFNULL(p_fiMontacargasId,0) <= 0 OR r.fiMontacargasId = p_fiMontacargasId)
    AND (TRIM(IFNULL(p_fcTipo,'')) = '' OR r.fcTipo = p_fcTipo)
    AND (IFNULL(p_fiUsuarioId,0) <= 0 OR r.fiUsuarioId = p_fiUsuarioId)
  ORDER BY r.fdFecha DESC, r.fiId DESC
  LIMIT 2000;
END$$

DELIMITER ;
