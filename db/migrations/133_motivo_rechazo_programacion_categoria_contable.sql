-- 133 (petición 2026-11-21, evaluar/detalle):
--  1) Motivo de rechazo como catálogo (motivorechazo: código, nombre, descripción, orden, activo) con CRUD en Catálogos.
--     Al rechazar se elige el motivo (obligatorio) + comentario; se guarda en ticket.fiMotivoRechazoId y en el historial
--     (ticketestado.fiMotivoRechazoId). sp_ticket_cambiar_estado recibe el motivo en p_fiMotivoEsperaId (mismo
--     parámetro que el motivo de espera, para no cambiar la firma): EN_ESPERA → motivoespera, RECHAZADO → motivorechazo.
--  2) Prioridad obligatoria también para asignar e iniciar el trabajo (antes solo para aprobar, en TicketServicio).
--  3) Programación: sp_ticket_asignar deja en el historial "Programado para…" / "Reprogramado: A → B" y devuelve
--     'programacion' en fjData (PROGRAMADA, REPROGRAMADA, QUITADA, SIN_CAMBIO, SIN_FECHA) para avisar al solicitante.
--     sp_ticket_programados_listar: próximos trabajos programados (solicitante: suyos y de su sucursal).
--  4) Categoría contable (categoriacontable: OPEX, CAPEX sostenimiento, CAPEX crecimiento; editable) que Mantenimiento
--     asigna al evaluar (sp_ticket_cambiar_categoria_contable). Reportes: migración 134.
--  sp_ticket_obtener (desde 131) y sp_correo_ticket_datos (desde 125) devuelven motivo de rechazo y categoría contable.
-- Idempotente.

SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS motivorechazo (
  fiId INT NOT NULL AUTO_INCREMENT,
  fcCodigo VARCHAR(30) NOT NULL,
  fcNombre VARCHAR(100) NOT NULL,
  fcDescripcion VARCHAR(300) NULL,
  fiOrden INT NOT NULL DEFAULT 0,
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fiCreadoPor INT NULL,
  fdModificado DATETIME NULL,
  fiModificadoPor INT NULL,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_motivorechazo_codigo (fcCodigo),
  KEY ix_motivorechazo_orden (fiOrden),
  KEY ix_motivorechazo_activo (fbActivo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS categoriacontable (
  fiId INT NOT NULL AUTO_INCREMENT,
  fcCodigo VARCHAR(30) NOT NULL,
  fcNombre VARCHAR(100) NOT NULL,
  fcDescripcion VARCHAR(300) NULL,
  fiOrden INT NOT NULL DEFAULT 0,
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fiCreadoPor INT NULL,
  fdModificado DATETIME NULL,
  fiModificadoPor INT NULL,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_categoriacontable_codigo (fcCodigo),
  KEY ix_categoriacontable_orden (fiOrden),
  KEY ix_categoriacontable_activo (fbActivo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Datos de prueba (editables en Catálogos).
INSERT IGNORE INTO motivorechazo (fcCodigo, fcNombre, fcDescripcion, fiOrden) VALUES
  ('NO_MANTENIMIENTO', 'No corresponde a Mantenimiento', 'La solicitud no es un trabajo del departamento de Mantenimiento.', 10),
  ('INFO_INCOMPLETA', 'Información incompleta', 'Falta información para evaluar (ubicación, activo, fotos o descripción).', 20),
  ('DUPLICADO', 'Duplicado', 'Ya existe otro ticket abierto por el mismo problema.', 30),
  ('FUERA_ALCANCE', 'Fuera de alcance (mobiliario/racks/equipo pesado)', 'Mobiliario, racks o equipo pesado: no los atiende Mantenimiento.', 40),
  ('OTRA_AREA', 'Lo resuelve otra área', 'Lo atiende otra área (TI, Compras, Seguridad, etc.).', 50),
  ('NO_JUSTIFICADA', 'Solicitud no justificada', 'No se justifica el trabajo o el gasto solicitado.', 60);

INSERT IGNORE INTO categoriacontable (fcCodigo, fcNombre, fcDescripcion, fiOrden) VALUES
  ('OPEX', 'OPEX', 'Gasto operativo: reparaciones y mantenimiento que conservan el activo sin ampliar su vida útil.', 10),
  ('CAPEX_SOSTENIMIENTO', 'CAPEX sostenimiento', 'Inversión para mantener la capacidad actual (reemplazos o mejoras mayores).', 20),
  ('CAPEX_CRECIMIENTO', 'CAPEX crecimiento', 'Inversión que amplía la capacidad o agrega activos nuevos.', 30);

-- Columnas nuevas (con índice y FK), solo si no existen.
SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ticket' AND COLUMN_NAME = 'fiMotivoRechazoId');
SET @sql := IF(@c = 0, 'ALTER TABLE ticket ADD COLUMN fiMotivoRechazoId INT NULL AFTER fiMotivoEsperaId, ADD KEY ix_ticket_motivorechazo (fiMotivoRechazoId), ADD CONSTRAINT fk_ticket_motivorechazo FOREIGN KEY (fiMotivoRechazoId) REFERENCES motivorechazo (fiId)', 'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ticket' AND COLUMN_NAME = 'fiCategoriaContableId');
SET @sql := IF(@c = 0, 'ALTER TABLE ticket ADD COLUMN fiCategoriaContableId INT NULL AFTER fiCategoriaId, ADD KEY ix_ticket_categoriacontable (fiCategoriaContableId), ADD CONSTRAINT fk_ticket_categoriacontable FOREIGN KEY (fiCategoriaContableId) REFERENCES categoriacontable (fiId)', 'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ticketestado' AND COLUMN_NAME = 'fiMotivoRechazoId');
SET @sql := IF(@c = 0, 'ALTER TABLE ticketestado ADD COLUMN fiMotivoRechazoId INT NULL AFTER fiMotivoEsperaId, ADD KEY ix_ticketestado_motivorechazo (fiMotivoRechazoId), ADD CONSTRAINT fk_ticketestado_motivorechazo FOREIGN KEY (fiMotivoRechazoId) REFERENCES motivorechazo (fiId)', 'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- Índice para los próximos trabajos programados.
SET @c := (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ticket' AND INDEX_NAME = 'ix_ticket_fechaprogramada');
SET @sql := IF(@c = 0, 'ALTER TABLE ticket ADD KEY ix_ticket_fechaprogramada (fdFechaProgramada)', 'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ===================== Catálogos =====================
DROP PROCEDURE IF EXISTS sp_catalogo_motivorechazo_listar;
DROP PROCEDURE IF EXISTS sp_catalogo_motivorechazo_obtener;
DROP PROCEDURE IF EXISTS sp_catalogo_motivorechazo_guardar;
DROP PROCEDURE IF EXISTS sp_catalogo_motivorechazo_activar;
DELIMITER $$
CREATE PROCEDURE sp_catalogo_motivorechazo_listar(IN p_fbSoloActivos TINYINT)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT m.fiId, m.fcCodigo, m.fcNombre, m.fcDescripcion, m.fiOrden, m.fbActivo, m.fdCreado, m.fdModificado
  FROM motivorechazo m
  WHERE (IFNULL(p_fbSoloActivos, 1) = 0 OR m.fbActivo = 1)
  ORDER BY m.fiOrden, m.fcNombre;
END$$

CREATE PROCEDURE sp_catalogo_motivorechazo_obtener(IN p_fiId INT)
proc: BEGIN
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM motivorechazo WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El motivo de rechazo no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('motivorechazo', p_fiId) AS fjData;
  SELECT m.fiId, m.fcCodigo, m.fcNombre, m.fcDescripcion, m.fiOrden, m.fbActivo, m.fdCreado, m.fiCreadoPor, m.fdModificado, m.fiModificadoPor
  FROM motivorechazo m WHERE m.fiId = p_fiId;
END$$

CREATE PROCEDURE sp_catalogo_motivorechazo_guardar(
  IN p_fiId INT, IN p_fcCodigo VARCHAR(30), IN p_fcNombre VARCHAR(100), IN p_fcDescripcion VARCHAR(300),
  IN p_fiOrden INT, IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el motivo de rechazo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  IF TRIM(IFNULL(p_fcCodigo,'')) = '' THEN SELECT 400 AS fiCodigo, 'El código es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF TRIM(IFNULL(p_fcNombre,'')) = '' THEN SELECT 400 AS fiCodigo, 'El nombre es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  START TRANSACTION;
  IF p_fiId IS NULL OR p_fiId <= 0 THEN
    IF EXISTS (SELECT 1 FROM motivorechazo WHERE fcCodigo = TRIM(p_fcCodigo)) THEN
      ROLLBACK; SELECT 409 AS fiCodigo, 'Ya existe un motivo de rechazo con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM motivorechazo WHERE fcNombre = TRIM(p_fcNombre)) THEN
      ROLLBACK; SELECT 409 AS fiCodigo, 'Ya existe un motivo de rechazo con ese nombre' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    INSERT INTO motivorechazo (fcCodigo, fcNombre, fcDescripcion, fiOrden, fiCreadoPor, fbActivo)
    VALUES (UPPER(TRIM(p_fcCodigo)), TRIM(p_fcNombre), NULLIF(TRIM(p_fcDescripcion),''), IFNULL(p_fiOrden,0), p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID(); COMMIT;
    SELECT 201 AS fiCodigo, 'Motivo de rechazo creado correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('motivorechazo', v_id) AS fjData;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM motivorechazo WHERE fiId = p_fiId) THEN
      ROLLBACK; SELECT 404 AS fiCodigo, 'El motivo de rechazo no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM motivorechazo WHERE fcCodigo = TRIM(p_fcCodigo) AND fiId <> p_fiId) THEN
      ROLLBACK; SELECT 409 AS fiCodigo, 'Ya existe un motivo de rechazo con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM motivorechazo WHERE fcNombre = TRIM(p_fcNombre) AND fiId <> p_fiId) THEN
      ROLLBACK; SELECT 409 AS fiCodigo, 'Ya existe un motivo de rechazo con ese nombre' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    UPDATE motivorechazo SET fcCodigo = UPPER(TRIM(p_fcCodigo)), fcNombre = TRIM(p_fcNombre), fcDescripcion = NULLIF(TRIM(p_fcDescripcion),''),
      fiOrden = IFNULL(p_fiOrden,0), fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId WHERE fiId = p_fiId;
    SET v_id = p_fiId; COMMIT;
    SELECT 200 AS fiCodigo, 'Motivo de rechazo guardado correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('motivorechazo', v_id) AS fjData;
  END IF;
END$$

CREATE PROCEDURE sp_catalogo_motivorechazo_activar(IN p_fiId INT, IN p_fbActivo TINYINT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al actualizar el motivo de rechazo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM motivorechazo WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El motivo de rechazo no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  START TRANSACTION;
  UPDATE motivorechazo SET fbActivo = IF(IFNULL(p_fbActivo,0)=1,1,0), fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId WHERE fiId = p_fiId;
  COMMIT;
  SELECT 200 AS fiCodigo, IF(IFNULL(p_fbActivo,0)=1,'Motivo de rechazo activado correctamente','Motivo de rechazo desactivado correctamente') AS fcMensaje,
         1 AS fbSucces, JSON_OBJECT('motivorechazo', p_fiId) AS fjData;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS sp_catalogo_categoriacontable_listar;
DROP PROCEDURE IF EXISTS sp_catalogo_categoriacontable_obtener;
DROP PROCEDURE IF EXISTS sp_catalogo_categoriacontable_guardar;
DROP PROCEDURE IF EXISTS sp_catalogo_categoriacontable_activar;
DELIMITER $$
CREATE PROCEDURE sp_catalogo_categoriacontable_listar(IN p_fbSoloActivos TINYINT)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT m.fiId, m.fcCodigo, m.fcNombre, m.fcDescripcion, m.fiOrden, m.fbActivo, m.fdCreado, m.fdModificado
  FROM categoriacontable m
  WHERE (IFNULL(p_fbSoloActivos, 1) = 0 OR m.fbActivo = 1)
  ORDER BY m.fiOrden, m.fcNombre;
END$$

CREATE PROCEDURE sp_catalogo_categoriacontable_obtener(IN p_fiId INT)
proc: BEGIN
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM categoriacontable WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'La categoría contable no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('categoriacontable', p_fiId) AS fjData;
  SELECT m.fiId, m.fcCodigo, m.fcNombre, m.fcDescripcion, m.fiOrden, m.fbActivo, m.fdCreado, m.fiCreadoPor, m.fdModificado, m.fiModificadoPor
  FROM categoriacontable m WHERE m.fiId = p_fiId;
END$$

CREATE PROCEDURE sp_catalogo_categoriacontable_guardar(
  IN p_fiId INT, IN p_fcCodigo VARCHAR(30), IN p_fcNombre VARCHAR(100), IN p_fcDescripcion VARCHAR(300),
  IN p_fiOrden INT, IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar la categoría contable' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  IF TRIM(IFNULL(p_fcCodigo,'')) = '' THEN SELECT 400 AS fiCodigo, 'El código es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF TRIM(IFNULL(p_fcNombre,'')) = '' THEN SELECT 400 AS fiCodigo, 'El nombre es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  START TRANSACTION;
  IF p_fiId IS NULL OR p_fiId <= 0 THEN
    IF EXISTS (SELECT 1 FROM categoriacontable WHERE fcCodigo = TRIM(p_fcCodigo)) THEN
      ROLLBACK; SELECT 409 AS fiCodigo, 'Ya existe una categoría contable con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM categoriacontable WHERE fcNombre = TRIM(p_fcNombre)) THEN
      ROLLBACK; SELECT 409 AS fiCodigo, 'Ya existe una categoría contable con ese nombre' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    INSERT INTO categoriacontable (fcCodigo, fcNombre, fcDescripcion, fiOrden, fiCreadoPor, fbActivo)
    VALUES (UPPER(TRIM(p_fcCodigo)), TRIM(p_fcNombre), NULLIF(TRIM(p_fcDescripcion),''), IFNULL(p_fiOrden,0), p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID(); COMMIT;
    SELECT 201 AS fiCodigo, 'Categoría contable creada correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('categoriacontable', v_id) AS fjData;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM categoriacontable WHERE fiId = p_fiId) THEN
      ROLLBACK; SELECT 404 AS fiCodigo, 'La categoría contable no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM categoriacontable WHERE fcCodigo = TRIM(p_fcCodigo) AND fiId <> p_fiId) THEN
      ROLLBACK; SELECT 409 AS fiCodigo, 'Ya existe una categoría contable con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM categoriacontable WHERE fcNombre = TRIM(p_fcNombre) AND fiId <> p_fiId) THEN
      ROLLBACK; SELECT 409 AS fiCodigo, 'Ya existe una categoría contable con ese nombre' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    UPDATE categoriacontable SET fcCodigo = UPPER(TRIM(p_fcCodigo)), fcNombre = TRIM(p_fcNombre), fcDescripcion = NULLIF(TRIM(p_fcDescripcion),''),
      fiOrden = IFNULL(p_fiOrden,0), fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId WHERE fiId = p_fiId;
    SET v_id = p_fiId; COMMIT;
    SELECT 200 AS fiCodigo, 'Categoría contable guardada correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('categoriacontable', v_id) AS fjData;
  END IF;
END$$

CREATE PROCEDURE sp_catalogo_categoriacontable_activar(IN p_fiId INT, IN p_fbActivo TINYINT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al actualizar la categoría contable' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM categoriacontable WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'La categoría contable no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  START TRANSACTION;
  UPDATE categoriacontable SET fbActivo = IF(IFNULL(p_fbActivo,0)=1,1,0), fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId WHERE fiId = p_fiId;
  COMMIT;
  SELECT 200 AS fiCodigo, IF(IFNULL(p_fbActivo,0)=1,'Categoría contable activada correctamente','Categoría contable desactivada correctamente') AS fcMensaje,
         1 AS fbSucces, JSON_OBJECT('categoriacontable', p_fiId) AS fjData;
END$$
DELIMITER ;

-- ===================== Ticket =====================
DROP PROCEDURE IF EXISTS sp_ticket_cambiar_estado;
DROP PROCEDURE IF EXISTS sp_ticket_asignar;
DROP PROCEDURE IF EXISTS sp_ticket_obtener;
DROP PROCEDURE IF EXISTS sp_correo_ticket_datos;
DROP PROCEDURE IF EXISTS sp_ticket_cambiar_categoria_contable;
DROP PROCEDURE IF EXISTS sp_ticket_programados_listar;
DELIMITER $$

-- Categoría contable del ticket (NULL = sin asignar). Corregible mientras el ticket no esté resuelto/cerrado.
CREATE PROCEDURE sp_ticket_cambiar_categoria_contable(
  IN p_fiTicketId INT,
  IN p_fiCategoriaContableId INT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_estadoId INT; DECLARE v_estadoCod VARCHAR(30); DECLARE v_final TINYINT;
  DECLARE v_ant INT; DECLARE v_cc INT; DECLARE v_histId INT; DECLARE v_texto VARCHAR(500);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al cambiar la categoría contable' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SET v_cc = NULLIF(p_fiCategoriaContableId, 0);
  IF p_fiTicketId IS NULL OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_cc IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categoriacontable WHERE fiId = v_cc AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La categoría contable no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  SELECT t.fiEstadoId, e.fcCodigo, e.fbFinal, t.fiCategoriaContableId INTO v_estadoId, v_estadoCod, v_final, v_ant
    FROM ticket t JOIN estado e ON e.fiId = t.fiEstadoId
   WHERE t.fiId = p_fiTicketId
   FOR UPDATE;
  IF v_estadoCod IN ('RESUELTO','VALIDADO','CERRADO','RECHAZADO') OR v_final = 1 THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'No se puede cambiar la categoría contable en el estado actual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF (v_ant <=> v_cc) THEN
    ROLLBACK; SELECT 200 AS fiCodigo, 'La categoría contable no cambió' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('ticket', p_fiTicketId) AS fjData; LEAVE proc;
  END IF;

  UPDATE ticket SET fiCategoriaContableId = v_cc, fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId WHERE fiId = p_fiTicketId;
  SET v_texto = CASE
    WHEN v_cc IS NULL THEN CONCAT('Categoría contable quitada (era ', IFNULL((SELECT fcNombre FROM categoriacontable WHERE fiId = v_ant), '—'), ')')
    WHEN v_ant IS NULL THEN CONCAT('Categoría contable establecida: ', (SELECT fcNombre FROM categoriacontable WHERE fiId = v_cc))
    ELSE CONCAT('Cambio de categoría contable: ', IFNULL((SELECT fcNombre FROM categoriacontable WHERE fiId = v_ant), '—'), ' → ',
                (SELECT fcNombre FROM categoriacontable WHERE fiId = v_cc))
  END;
  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoId, v_estadoId, LEFT(v_texto, 500), p_fiUsuarioId, NOW());
  SET v_histId = LAST_INSERT_ID();
  COMMIT;
  SELECT 200 AS fiCodigo, CASE WHEN v_cc IS NULL THEN 'Categoría contable quitada' WHEN v_ant IS NULL THEN 'Categoría contable establecida correctamente'
                               ELSE 'Categoría contable actualizada correctamente' END AS fcMensaje,
         1 AS fbSucces, JSON_OBJECT('ticket', p_fiTicketId, 'ticketestado', JSON_ARRAY(v_histId)) AS fjData;
END$$

-- Próximos trabajos programados (de hoy hasta p_fiDias días), sin tickets resueltos/cerrados/rechazados.
-- p_fbTodos = 1 (Mantenimiento/Jefatura/ADMIN): todos, filtrables por sucursal.
-- p_fbTodos = 0 (solicitante): los que creó y los de su sucursal.
CREATE PROCEDURE sp_ticket_programados_listar(
  IN p_fiUsuarioId INT,
  IN p_fbTodos TINYINT,
  IN p_fiSucursalId INT,
  IN p_fiDias INT,
  IN p_fiLimite INT
)
BEGIN
  DECLARE v_suc INT;
  DECLARE v_dias INT;
  DECLARE v_lim INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar los trabajos programados' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SET v_dias = IF(IFNULL(p_fiDias, 0) <= 0, 30, LEAST(p_fiDias, 366));
  SET v_lim = IF(IFNULL(p_fiLimite, 0) <= 0, 10, LEAST(p_fiLimite, 100));
  SELECT fiSucursalId INTO v_suc FROM usuario WHERE fiId = p_fiUsuarioId LIMIT 1;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT t.fiId, t.fcNumero, t.fdFechaProgramada, t.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         COALESCE(u.fcNombre, NULLIF(TRIM(t.fcUbicacionDetalle),'')) AS fcUbicacionNombre,
         LEFT(t.fcDescripcion, 140) AS fcDescripcion,
         e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre, e.fcColor AS fcEstadoColor,
         CASE WHEN t.fcTipoResponsable = 'PROVEEDOR' THEN COALESCE(NULLIF(TRIM(t.fcProveedorSapNombre),''), pr.fcNombre)
              ELSE tc.fcNombre END AS fcResponsableNombre,
         IF(t.fiSolicitanteId = p_fiUsuarioId, 1, 0) AS fbEsMio
  FROM ticket t
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN ubicacion u ON u.fiId = t.fiUbicacionId
  LEFT JOIN tecnico tc ON tc.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
  WHERE t.fbActivo = 1
    AND t.fdFechaProgramada IS NOT NULL
    AND t.fdFechaProgramada >= CURDATE()
    AND t.fdFechaProgramada < DATE_ADD(CURDATE(), INTERVAL v_dias + 1 DAY)
    AND e.fbFinal = 0 AND e.fcCodigo NOT IN ('RESUELTO','VALIDADO','CERRADO','RECHAZADO')
    AND (p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR t.fiSucursalId = p_fiSucursalId)
    AND (IFNULL(p_fbTodos, 0) = 1 OR t.fiSolicitanteId = p_fiUsuarioId OR (v_suc IS NOT NULL AND t.fiSucursalId = v_suc))
  ORDER BY t.fdFechaProgramada ASC, t.fiId ASC
  LIMIT v_lim;
END$$

CREATE PROCEDURE sp_ticket_cambiar_estado(
  IN p_fiTicketId INT,
  IN p_fcEstadoCodigo VARCHAR(30),
  IN p_fiMotivoEsperaId INT,
  IN p_fcComentario VARCHAR(500),
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_estadoActId INT;
  DECLARE v_estadoActCod VARCHAR(30);
  DECLARE v_estadoNuevoId INT;
  DECLARE v_estadoNuevoCod VARCHAR(30);
  DECLARE v_fbFinalAct TINYINT;
  DECLARE v_ok TINYINT DEFAULT 0;
  DECLARE v_min INT DEFAULT 0;
  DECLARE v_histId INT;
  DECLARE v_limResp DATETIME;
  DECLARE v_limSol DATETIME;
  DECLARE v_iniEsp DATETIME;
  DECLARE v_minEsp INT;
  DECLARE v_priResp DATETIME;
  DECLARE v_esEspera TINYINT DEFAULT 0;
  DECLARE v_tipoResp VARCHAR(20);
  DECLARE v_priId INT;
  DECLARE v_esRechazo TINYINT DEFAULT 0;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al cambiar el estado del ticket' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF p_fiTicketId IS NULL OR p_fiTicketId <= 0 OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF TRIM(IFNULL(p_fcEstadoCodigo,'')) = '' THEN
    SELECT 400 AS fiCodigo, 'El estado destino es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SET v_estadoNuevoCod = UPPER(TRIM(p_fcEstadoCodigo));
  SELECT fiId INTO v_estadoNuevoId FROM estado WHERE fcCodigo = v_estadoNuevoCod AND fbActivo = 1 LIMIT 1;
  IF v_estadoNuevoId IS NULL THEN
    SELECT 400 AS fiCodigo, 'El estado destino no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;

  SELECT t.fiEstadoId, e.fcCodigo, e.fbFinal, t.fdLimiteRespuesta, t.fdLimiteSolucion, t.fdInicioEspera, t.fiMinutosEnEspera, t.fdPrimeraRespuesta, t.fcTipoResponsable, t.fiPrioridadId
  INTO v_estadoActId, v_estadoActCod, v_fbFinalAct, v_limResp, v_limSol, v_iniEsp, v_minEsp, v_priResp, v_tipoResp, v_priId
  FROM ticket t INNER JOIN estado e ON e.fiId = t.fiEstadoId
  WHERE t.fiId = p_fiTicketId
  FOR UPDATE;

  IF v_fbFinalAct = 1 THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'El ticket ya está en un estado final' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  IF v_estadoActCod = 'RECIBIDO' AND v_estadoNuevoCod = 'EN_EVALUACION' THEN SET v_ok = 1; END IF;
  IF v_estadoActCod = 'EN_EVALUACION' AND v_estadoNuevoCod IN ('APROBADO','RECHAZADO') THEN SET v_ok = 1; END IF;
  IF v_estadoActCod = 'APROBADO' AND v_estadoNuevoCod = 'ASIGNADO' THEN SET v_ok = 1; END IF;
  IF v_estadoActCod = 'ASIGNADO' AND v_estadoNuevoCod = 'EN_PROCESO' THEN SET v_ok = 1; END IF;
  IF v_estadoActCod = 'EN_PROCESO' AND v_estadoNuevoCod IN ('EN_ESPERA','RESUELTO') THEN SET v_ok = 1; END IF;
  IF v_estadoActCod = 'EN_ESPERA' AND v_estadoNuevoCod = 'EN_PROCESO' THEN SET v_ok = 1; END IF;
  IF v_estadoActCod = 'RESUELTO' AND v_estadoNuevoCod IN ('VALIDADO','EN_PROCESO') THEN SET v_ok = 1; END IF;
  IF v_estadoActCod = 'VALIDADO' AND v_estadoNuevoCod = 'CERRADO' THEN SET v_ok = 1; END IF;

  IF v_ok = 0 THEN
    ROLLBACK;
    SELECT 409 AS fiCodigo, CONCAT('No se puede pasar de ', v_estadoActCod, ' a ', v_estadoNuevoCod) AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  IF v_estadoActCod = 'ASIGNADO' AND v_estadoNuevoCod = 'EN_PROCESO' AND (v_tipoResp IS NULL OR TRIM(v_tipoResp) = '') THEN
    ROLLBACK;
    SELECT 409 AS fiCodigo, 'Debe asignar un responsable antes de iniciar el trabajo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  -- Mig 133: sin prioridad no hay SLA; no se aprueba ni se inicia el trabajo.
  IF v_priId IS NULL AND (v_estadoNuevoCod = 'APROBADO' OR (v_estadoActCod = 'ASIGNADO' AND v_estadoNuevoCod = 'EN_PROCESO')) THEN
    ROLLBACK;
    SELECT 409 AS fiCodigo,
           IF(v_estadoNuevoCod = 'APROBADO', 'Establezca la prioridad del ticket antes de aprobarlo',
                                             'Establezca la prioridad del ticket antes de iniciar el trabajo') AS fcMensaje,
           0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  -- Mig 133: al rechazar, el motivo (catálogo motivorechazo) es obligatorio; llega en p_fiMotivoEsperaId.
  IF v_estadoNuevoCod = 'RECHAZADO' THEN
    SET v_esRechazo = 1;
    IF p_fiMotivoEsperaId IS NULL OR p_fiMotivoEsperaId <= 0 OR NOT EXISTS (SELECT 1 FROM motivorechazo WHERE fiId = p_fiMotivoEsperaId AND fbActivo = 1) THEN
      ROLLBACK; SELECT 400 AS fiCodigo, 'Seleccione el motivo del rechazo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
  END IF;

  IF v_estadoNuevoCod = 'EN_ESPERA' THEN
    SET v_esEspera = 1;
    IF p_fiMotivoEsperaId IS NULL OR p_fiMotivoEsperaId <= 0 OR NOT EXISTS (SELECT 1 FROM motivoespera WHERE fiId = p_fiMotivoEsperaId AND fbActivo = 1) THEN
      ROLLBACK; SELECT 400 AS fiCodigo, 'Debe indicar el motivo de espera' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
  END IF;

  IF v_estadoActCod = 'EN_ESPERA' AND v_iniEsp IS NOT NULL THEN
    SET v_min = TIMESTAMPDIFF(MINUTE, v_iniEsp, NOW());
    IF v_min < 0 THEN SET v_min = 0; END IF;
    SET v_minEsp = IFNULL(v_minEsp, 0) + v_min;
    IF v_limResp IS NOT NULL THEN SET v_limResp = DATE_ADD(v_limResp, INTERVAL v_min MINUTE); END IF;
    IF v_limSol IS NOT NULL THEN SET v_limSol = DATE_ADD(v_limSol, INTERVAL v_min MINUTE); END IF;
  END IF;

  UPDATE ticket SET
    fiEstadoId = v_estadoNuevoId,
    fiMotivoEsperaId = IF(v_esEspera = 1, p_fiMotivoEsperaId, NULL),
    fiMotivoRechazoId = IF(v_esRechazo = 1, p_fiMotivoEsperaId, fiMotivoRechazoId),
    fdInicioEspera = IF(v_esEspera = 1, NOW(), NULL),
    fiMinutosEnEspera = v_minEsp,
    fdLimiteRespuesta = v_limResp,
    fdLimiteSolucion = v_limSol,
    fdPrimeraRespuesta = IF(v_priResp IS NULL, NOW(), v_priResp),
    fbSlaRespuestaCumplido = IF(v_priResp IS NULL, IF(v_limResp IS NULL, NULL, IF(NOW() <= v_limResp, 1, 0)), fbSlaRespuestaCumplido),
    fdResuelto = IF(v_estadoNuevoCod = 'RESUELTO', NOW(), IF(v_estadoNuevoCod = 'EN_PROCESO' AND v_estadoActCod = 'RESUELTO', NULL, fdResuelto)),
    fbSlaSolucionCumplido = IF(v_estadoNuevoCod = 'RESUELTO', IF(v_limSol IS NULL, NULL, IF(NOW() <= v_limSol, 1, 0)),
                              IF(v_estadoNuevoCod = 'EN_PROCESO' AND v_estadoActCod = 'RESUELTO', NULL, fbSlaSolucionCumplido)),
    fdValidado = IF(v_estadoNuevoCod = 'VALIDADO', NOW(), fdValidado),
    fdCerrado = IF(v_estadoNuevoCod = 'CERRADO', NOW(), fdCerrado),
    fdModificado = NOW(),
    fiModificadoPor = p_fiUsuarioId
  WHERE fiId = p_fiTicketId;

  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fiMotivoEsperaId, fiMotivoRechazoId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (
    p_fiTicketId, v_estadoActId, v_estadoNuevoId,
    IF(v_esEspera = 1, p_fiMotivoEsperaId, NULL),
    IF(v_esRechazo = 1, p_fiMotivoEsperaId, NULL),
    NULLIF(TRIM(p_fcComentario),''),
    p_fiUsuarioId, NOW()
  );
  SET v_histId = LAST_INSERT_ID();

  COMMIT;
  SELECT 200 AS fiCodigo, 'Estado actualizado correctamente' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId, 'ticketestado', JSON_ARRAY(v_histId), 'estado', v_estadoNuevoCod) AS fjData;
END$$


CREATE PROCEDURE sp_ticket_asignar(
  IN p_fiTicketId INT,
  IN p_fcTipoResponsable VARCHAR(20),
  IN p_fiTecnicoId INT,
  IN p_fiProveedorId INT,
  IN p_fcProveedorSapCodigo VARCHAR(50),
  IN p_fcProveedorSapNombre VARCHAR(200),
  IN p_fdFechaProgramada DATETIME,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_estadoId INT; DECLARE v_estadoCod VARCHAR(30); DECLARE v_tipo VARCHAR(20);
  DECLARE v_asignadoId INT; DECLARE v_histId INT;
  DECLARE v_priResp DATETIME; DECLARE v_limResp DATETIME;
  DECLARE v_nuevaPri DATETIME; DECLARE v_slaResp TINYINT;
  DECLARE v_sapCod VARCHAR(50); DECLARE v_sapNom VARCHAR(200);
  DECLARE v_provLocal INT;
  DECLARE v_antNom VARCHAR(200); DECLARE v_nuevoNom VARCHAR(200);
  DECLARE v_coment VARCHAR(500); DECLARE v_cambio TINYINT DEFAULT 0;
  DECLARE v_priId INT; DECLARE v_progAnt DATETIME; DECLARE v_prog VARCHAR(20); DECLARE v_progTxt VARCHAR(200);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al asignar el ticket' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  IF p_fiTicketId IS NULL OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SET v_tipo = UPPER(TRIM(IFNULL(p_fcTipoResponsable,'')));
  IF v_tipo NOT IN ('INTERNO','PROVEEDOR') OR NOT EXISTS (SELECT 1 FROM tiporesponsable WHERE fcCodigo = v_tipo AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'Seleccione un tipo de responsable válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_tipo = 'INTERNO' AND (p_fiTecnicoId IS NULL OR p_fiTecnicoId <= 0 OR NOT EXISTS (SELECT 1 FROM tecnico WHERE fiId = p_fiTecnicoId AND fbActivo = 1)) THEN
    SELECT 400 AS fiCodigo, 'Seleccione el técnico' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SET v_sapCod = NULLIF(TRIM(IFNULL(p_fcProveedorSapCodigo,'')), '');
  SET v_sapNom = NULLIF(TRIM(IFNULL(p_fcProveedorSapNombre,'')), '');
  SET v_provLocal = NULL;
  IF v_tipo = 'PROVEEDOR' THEN
    IF v_sapCod IS NOT NULL AND v_sapNom IS NOT NULL THEN
      SET v_provLocal = NULL;
    ELSEIF p_fiProveedorId IS NOT NULL AND p_fiProveedorId > 0 AND EXISTS (SELECT 1 FROM proveedor WHERE fiId = p_fiProveedorId AND fbActivo = 1) THEN
      SET v_provLocal = p_fiProveedorId;
      SELECT fcNombre INTO v_sapNom FROM proveedor WHERE fiId = p_fiProveedorId LIMIT 1;
    ELSE
      SELECT 400 AS fiCodigo, 'Seleccione el proveedor' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    SET v_nuevoNom = v_sapNom;
  ELSE
    SELECT fcNombre INTO v_nuevoNom FROM tecnico WHERE fiId = p_fiTecnicoId LIMIT 1;
  END IF;

  SELECT fiId INTO v_asignadoId FROM estado WHERE fcCodigo = 'ASIGNADO' AND fbActivo = 1 LIMIT 1;

  START TRANSACTION;

  -- Responsable anterior (para el historial "X → Y").
  SELECT t.fiEstadoId, e.fcCodigo, t.fdPrimeraRespuesta, t.fdLimiteRespuesta, t.fiPrioridadId, t.fdFechaProgramada,
         CASE WHEN t.fcTipoResponsable = 'PROVEEDOR' THEN COALESCE(NULLIF(t.fcProveedorSapNombre,''), pr.fcNombre)
              WHEN t.fiTecnicoId IS NOT NULL THEN tc.fcNombre END
  INTO v_estadoId, v_estadoCod, v_priResp, v_limResp, v_priId, v_progAnt, v_antNom
  FROM ticket t
  JOIN estado e ON e.fiId = t.fiEstadoId
  LEFT JOIN tecnico tc ON tc.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
  WHERE t.fiId = p_fiTicketId
  FOR UPDATE;

  IF v_estadoCod NOT IN ('APROBADO','ASIGNADO','EN_PROCESO') THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'El ticket no puede asignarse en su estado actual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  -- Mig 133: sin prioridad no hay SLA; no se asigna (emergencias incluidas).
  IF v_priId IS NULL THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'Establezca la prioridad del ticket antes de asignarlo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  -- Mig 133: programación (el solicitante recibe correo cuando se programa o reprograma).
  SET v_prog = CASE
      WHEN p_fdFechaProgramada IS NULL AND v_progAnt IS NULL THEN 'SIN_FECHA'
      WHEN p_fdFechaProgramada IS NULL THEN 'QUITADA'
      WHEN v_progAnt IS NULL THEN 'PROGRAMADA'
      WHEN p_fdFechaProgramada = v_progAnt THEN 'SIN_CAMBIO'
      ELSE 'REPROGRAMADA' END;
  SET v_progTxt = CASE v_prog
      WHEN 'PROGRAMADA' THEN CONCAT('Programado para el ', DATE_FORMAT(p_fdFechaProgramada, '%d/%m/%Y %H:%i'))
      WHEN 'REPROGRAMADA' THEN CONCAT('Reprogramado: ', DATE_FORMAT(v_progAnt, '%d/%m/%Y %H:%i'), ' → ', DATE_FORMAT(p_fdFechaProgramada, '%d/%m/%Y %H:%i'))
      WHEN 'QUITADA' THEN CONCAT('Se quitó la fecha programada (era ', DATE_FORMAT(v_progAnt, '%d/%m/%Y %H:%i'), ')')
      ELSE NULL END;

  SET v_cambio = IF(v_antNom IS NOT NULL AND v_antNom <> IFNULL(v_nuevoNom, ''), 1, 0);
  SET v_coment = LEFT(CASE
      WHEN v_antNom IS NULL THEN CONCAT('Ticket asignado a ', IFNULL(v_nuevoNom, '—'))
      WHEN v_cambio = 1 THEN CONCAT('Responsable: ', v_antNom, ' → ', IFNULL(v_nuevoNom, '—'))
      ELSE CONCAT('Responsable sin cambios (', v_antNom, ')')
    END, 500);
  SET v_coment = LEFT(CONCAT(v_coment, IFNULL(CONCAT('. ', v_progTxt), '')), 500);

  IF v_priResp IS NULL AND v_estadoCod = 'APROBADO' THEN
    SET v_nuevaPri = NOW();
    SET v_slaResp = IF(NOW() <= IFNULL(v_limResp, NOW()), 1, 0);
  ELSE
    SET v_nuevaPri = v_priResp;
    SET v_slaResp = NULL;
  END IF;

  UPDATE ticket SET
    fcTipoResponsable = v_tipo,
    fiTecnicoId = IF(v_tipo = 'INTERNO', p_fiTecnicoId, NULL),
    fiProveedorId = IF(v_tipo = 'PROVEEDOR', v_provLocal, NULL),
    fcProveedorSapCodigo = IF(v_tipo = 'PROVEEDOR', v_sapCod, NULL),
    fcProveedorSapNombre = IF(v_tipo = 'PROVEEDOR', v_sapNom, NULL),
    fdFechaProgramada = p_fdFechaProgramada,
    fiEstadoId = IF(v_estadoCod = 'APROBADO', v_asignadoId, fiEstadoId),
    fdPrimeraRespuesta = IF(v_nuevaPri IS NOT NULL, v_nuevaPri, fdPrimeraRespuesta),
    fbSlaRespuestaCumplido = IF(v_slaResp IS NOT NULL, v_slaResp, fbSlaRespuestaCumplido),
    fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
  WHERE fiId = p_fiTicketId;

  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoId, IF(v_estadoCod = 'APROBADO', v_asignadoId, v_estadoId), v_coment, p_fiUsuarioId, NOW());
  SET v_histId = LAST_INSERT_ID();
  COMMIT;

  SELECT 200 AS fiCodigo, 'Ticket asignado correctamente' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId, 'ticketestado', JSON_ARRAY(v_histId),
                     'cambioResponsable', JSON_EXTRACT(IF(v_cambio = 1, 'true', 'false'), '$'),
                     'primeraAsignacion', JSON_EXTRACT(IF(v_antNom IS NULL, 'true', 'false'), '$'),
                     'programacion', v_prog,
                     'fechaProgramadaAnterior', DATE_FORMAT(v_progAnt, '%Y-%m-%dT%H:%i:%s')) AS fjData;
END$$


CREATE PROCEDURE sp_ticket_obtener(IN p_fiTicketId INT)
proc: BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar el ticket' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  IF p_fiTicketId IS NULL OR p_fiTicketId <= 0 OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('ticket', p_fiTicketId) AS fjData;

  SELECT t.fiId, t.fcNumero, t.fdFechaIngreso, t.fiSolicitanteId, t.fcSolicitanteNombre, t.fcCargo, t.fcCorreo, t.fcTelefono,
         t.fiSucursalId, s.fcNombre AS fcSucursalNombre, s.fcCodigo AS fcSucursalCodigo,
         t.fiAreaId, ar.fcNombre AS fcAreaNombre, t.fiDepartamentoId, dp.fcNombre AS fcDepartamentoNombre,
         t.fiUbicacionId, u.fcNombre AS fcUbicacionNombre, t.fcUbicacionDetalle,
         t.fiActivoId, a.fcNombre AS fcActivoNombre, a.fcCodigo AS fcActivoCodigo,
         t.fiTipoMantenimientoId, tm.fcNombre AS fcTipoNombre, tm.fcCodigo AS fcTipoCodigo,
         tm.fbRequiereAprobacion, tm.fbEsPreventivo, tm.fbEsPostFalla, tm.fbRequiereFechaSugerida,
         t.fiCategoriaId, c.fcNombre AS fcCategoriaNombre, c.fcCodigo AS fcCategoriaCodigo,
         t.fiPrioridadId, p.fcNombre AS fcPrioridadNombre, p.fcCodigo AS fcPrioridadCodigo, p.fcColor AS fcPrioridadColor,
         p.fiHorasRespuesta, p.fiHorasSolucion,
         t.fcDescripcion, t.fdFechaSugerida,
         t.fiEstadoId, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre, e.fcColor AS fcEstadoColor, e.fbFinal,
         t.fiMotivoEsperaId, me.fcNombre AS fcMotivoEsperaNombre,
         t.fiMotivoRechazoId, mr.fcNombre AS fcMotivoRechazoNombre,
         t.fiCategoriaContableId, cc.fcNombre AS fcCategoriaContableNombre,
         t.fcTipoResponsable, t.fiTecnicoId, tec.fcNombre AS fcTecnicoNombre,
         t.fiProveedorId, t.fcProveedorSapCodigo, t.fcProveedorSapNombre,
         COALESCE(NULLIF(TRIM(t.fcProveedorSapNombre),''), pr.fcNombre) AS fcProveedorNombre,
         t.fdFechaProgramada, t.fdFechaInicio, t.fdFechaFin, t.fnHorasTrabajadas,
         t.fnCostoManoObra, t.fnCostoMateriales, t.fnCostoProveedor,
         t.fcDiagnostico, t.fcCausaRaiz, t.fcTrabajoRealizado, t.fcAccionesPreventivas,
         t.fbReincidencia, t.fiTicketReincidenteId, tr.fcNumero AS fcTicketReincidenteNumero,
         t.fdLimiteRespuesta, t.fdLimiteSolucion, t.fdPrimeraRespuesta, t.fdResuelto, t.fdValidado, t.fdCerrado,
         t.fdInicioEspera, t.fiMinutosEnEspera, t.fbSlaRespuestaCumplido, t.fbSlaSolucionCumplido, t.fbCierreAutomatico,
         CASE
           WHEN e.fbFinal = 1 OR e.fcCodigo IN ('CERRADO','RECHAZADO','VALIDADO') THEN 'GRIS'
           WHEN t.fdLimiteSolucion IS NOT NULL AND NOW() > t.fdLimiteSolucion THEN 'ROJO'
           WHEN t.fdLimiteSolucion IS NOT NULL AND TIMESTAMPDIFF(SECOND, t.fdCreado, NOW()) >=
                0.75 * TIMESTAMPDIFF(SECOND, t.fdCreado, t.fdLimiteSolucion) THEN 'AMARILLO'
           ELSE 'VERDE'
         END AS fcSemaforoSla
  FROM ticket t
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  INNER JOIN tipomantenimiento tm ON tm.fiId = t.fiTipoMantenimientoId
  LEFT JOIN categoria c ON c.fiId = t.fiCategoriaId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  LEFT JOIN area ar ON ar.fiId = t.fiAreaId
  LEFT JOIN departamento dp ON dp.fiId = t.fiDepartamentoId
  LEFT JOIN ubicacion u ON u.fiId = t.fiUbicacionId
  LEFT JOIN activo a ON a.fiId = t.fiActivoId
  LEFT JOIN motivoespera me ON me.fiId = t.fiMotivoEsperaId
  LEFT JOIN motivorechazo mr ON mr.fiId = t.fiMotivoRechazoId
  LEFT JOIN categoriacontable cc ON cc.fiId = t.fiCategoriaContableId
  LEFT JOIN tecnico tec ON tec.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
  LEFT JOIN ticket tr ON tr.fiId = t.fiTicketReincidenteId
  WHERE t.fiId = p_fiTicketId;

  SELECT te.fiId, te.fiTicketId, te.fiEstadoAnteriorId, ea.fcCodigo AS fcEstadoAnteriorCodigo, ea.fcNombre AS fcEstadoAnteriorNombre,
         te.fiEstadoId, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre, e.fcColor AS fcEstadoColor,
         te.fiMotivoEsperaId, me.fcNombre AS fcMotivoEsperaNombre,
         te.fiMotivoRechazoId, mrh.fcNombre AS fcMotivoRechazoNombre, te.fcComentario, te.fiUsuarioId,
         us.fcNombre AS fcUsuarioNombre, te.fdFecha
  FROM ticketestado te
  INNER JOIN estado e ON e.fiId = te.fiEstadoId
  LEFT JOIN estado ea ON ea.fiId = te.fiEstadoAnteriorId
  LEFT JOIN motivoespera me ON me.fiId = te.fiMotivoEsperaId
  LEFT JOIN motivorechazo mrh ON mrh.fiId = te.fiMotivoRechazoId
  LEFT JOIN usuario us ON us.fiId = te.fiUsuarioId
  WHERE te.fiTicketId = p_fiTicketId
  ORDER BY te.fdFecha ASC, te.fiId ASC;

  SELECT m.fiId, m.fiTicketId, m.fcCodigoSap, m.fcBodega, m.fcDescripcion, m.fnCantidad, m.fcUnidad, m.fnCostoUnitario, m.fnTotal, m.fdCreado, m.fiCreadoPor
  FROM ticketmaterial m WHERE m.fiTicketId = p_fiTicketId AND m.fbActivo = 1 ORDER BY m.fiId;

  SELECT en.fiId, en.fiTicketId, en.fiCiclo, en.fiCalificacion, en.fbConforme, en.fcComentario, en.fdFecha, en.fiUsuarioId
  FROM ticketencuesta en WHERE en.fiTicketId = p_fiTicketId
  ORDER BY en.fiCiclo DESC, en.fiId DESC
  LIMIT 1;

  SELECT co.fiId, co.fiTicketId, co.fcComentario, co.fbInterno, co.fiUsuarioId, us.fcNombre AS fcUsuarioNombre, co.fdFecha
  FROM ticketcomentario co
  LEFT JOIN usuario us ON us.fiId = co.fiUsuarioId
  WHERE co.fiTicketId = p_fiTicketId AND co.fbActivo = 1
  ORDER BY co.fdFecha ASC, co.fiId ASC;

  -- Presupuestos del proveedor externo (mig 117; nivel actual mig 118).
  SELECT p.fiId, p.fiTicketId, p.fcProveedorCodigo, p.fcProveedorNombre, p.fnMonto, p.fcDescripcion, p.fiAdjuntoId,
         a.fcNombreOriginal AS fcAdjuntoNombre, p.fcEstado, p.fcComentarioDecision, p.fdDecision,
         ud.fcNombre AS fcDecididoPorNombre, p.fdCreado, uc.fcNombre AS fcCreadoPorNombre,
         p.fiNivelActual, pn.fcNombre AS fcNivelActualNombre
  FROM ticketpresupuesto p
  LEFT JOIN adjunto a ON a.fiId = p.fiAdjuntoId
  LEFT JOIN usuario ud ON ud.fiId = p.fiDecididoPor
  LEFT JOIN usuario uc ON uc.fiId = p.fiCreadoPor
  LEFT JOIN presupuestonivel pn ON pn.fiNivel = p.fiNivelActual
  WHERE p.fiTicketId = p_fiTicketId AND p.fbActivo = 1
  ORDER BY p.fiId DESC;

  -- Pasos de la aprobación escalonada (mig 118): quién, cuándo, nivel, monto, acción y comentario.
  SELECT ps.fiId, ps.fiPresupuestoId, ps.fiNivel, ps.fcNivelNombre, ps.fnMonto, ps.fcAccion, ps.fcComentario,
         ps.fiUsuarioId, us.fcNombre AS fcUsuarioNombre, ps.fdFecha
  FROM ticketpresupuestopaso ps
  LEFT JOIN usuario us ON us.fiId = ps.fiUsuarioId
  WHERE ps.fiTicketId = p_fiTicketId
  ORDER BY ps.fdFecha ASC, ps.fiId ASC;

  -- Niveles de aprobación configurados con su límite (NULL = sin límite definido) (mig 118).
  SELECT n.fiNivel, n.fcNombre, n.fiRolId, r.fcCodigo AS fcRolCodigo, n.fiUsuarioId, un.fcNombre AS fcUsuarioNombre,
         fn_presupuesto_nivel_limite(n.fiNivel) AS fnMontoLimite,
         IF(fn_presupuesto_nivel_siguiente(n.fiNivel) IS NULL, 1, 0) AS fbUltimo
  FROM presupuestonivel n
  LEFT JOIN rol r ON r.fiId = n.fiRolId
  LEFT JOIN usuario un ON un.fiId = n.fiUsuarioId
  WHERE n.fbActivo = 1 AND (n.fiRolId IS NOT NULL OR n.fiUsuarioId IS NOT NULL)
  ORDER BY n.fiNivel;
END$$


CREATE PROCEDURE sp_correo_ticket_datos(IN p_fiTicketId INT)
proc: BEGIN
  IF NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('ticket', p_fiTicketId) AS fjData;

  SELECT t.fiId, t.fcNumero, t.fdFechaIngreso, t.fcDescripcion, t.fcSolicitanteNombre,
         s.fcNombre AS fcSucursalNombre, IFNULL(p.fcNombre, 'Sin asignar') AS fcPrioridadNombre, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre,
         tm.fcNombre AS fcTipoNombre, IFNULL(tm.fbRequiereAprobacion, 1) AS fbRequiereAprobacion,
         c.fcNombre AS fcCategoriaNombre, me.fcNombre AS fcMotivoEsperaNombre, mr.fcNombre AS fcMotivoRechazoNombre,
         t.fcTipoResponsable,
         CASE WHEN t.fcTipoResponsable = 'PROVEEDOR' THEN COALESCE(NULLIF(t.fcProveedorSapNombre,''), pr.fcNombre) ELSE tc.fcNombre END AS fcResponsableNombre,
         t.fdFechaProgramada, t.fdLimiteRespuesta, t.fdLimiteSolucion,
         (SELECT h.fcComentario FROM ticketestado h WHERE h.fiTicketId = t.fiId ORDER BY h.fiId DESC LIMIT 1) AS fcUltimoComentario
  FROM ticket t
  JOIN estado e ON e.fiId = t.fiEstadoId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  LEFT JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN tipomantenimiento tm ON tm.fiId = t.fiTipoMantenimientoId
  LEFT JOIN categoria c ON c.fiId = t.fiCategoriaId
  LEFT JOIN motivoespera me ON me.fiId = t.fiMotivoEsperaId
  LEFT JOIN motivorechazo mr ON mr.fiId = t.fiMotivoRechazoId
  LEFT JOIN tecnico tc ON tc.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
  WHERE t.fiId = p_fiTicketId;

  SELECT 'SOLICITANTE' AS fcGrupo, COALESCE(NULLIF(TRIM(t.fcCorreo),''), u.fcCorreo) AS fcCorreo,
         COALESCE(NULLIF(t.fcSolicitanteNombre,''), u.fcNombre) AS fcNombre
    FROM ticket t LEFT JOIN usuario u ON u.fiId = t.fiSolicitanteId
   WHERE t.fiId = p_fiTicketId AND COALESCE(NULLIF(TRIM(t.fcCorreo),''), u.fcCorreo) IS NOT NULL
  UNION ALL
  SELECT 'RESPONSABLE', ut.fcCorreo, tc.fcNombre
    FROM ticket t JOIN tecnico tc ON tc.fiId = t.fiTecnicoId JOIN usuario ut ON ut.fiId = tc.fiUsuarioId AND ut.fbActivo = 1
   WHERE t.fiId = p_fiTicketId AND IFNULL(t.fcTipoResponsable,'INTERNO') <> 'PROVEEDOR' AND TRIM(IFNULL(ut.fcCorreo,'')) <> ''
  UNION ALL
  SELECT 'RESPONSABLE', pr.fcCorreo, pr.fcNombre
    FROM ticket t JOIN proveedor pr ON pr.fiId = t.fiProveedorId
   WHERE t.fiId = p_fiTicketId AND t.fcTipoResponsable = 'PROVEEDOR' AND TRIM(IFNULL(pr.fcCorreo,'')) <> ''
  UNION ALL
  SELECT 'JEFATURA', u.fcCorreo, u.fcNombre
    FROM usuario u JOIN rol r ON r.fiId = u.fiRolId AND r.fcCodigo = 'JEFATURA' AND r.fbActivo = 1
    JOIN ticket t ON t.fiId = p_fiTicketId
   WHERE u.fbActivo = 1 AND TRIM(IFNULL(u.fcCorreo,'')) <> ''
     AND (u.fiSucursalId IS NULL OR u.fiSucursalId = t.fiSucursalId)
  UNION ALL
  SELECT 'MANTENIMIENTO', u.fcCorreo, u.fcNombre
    FROM usuario u JOIN rol r ON r.fiId = u.fiRolId AND r.fcCodigo IN ('MANTENIMIENTO','ADMIN') AND r.fbActivo = 1
   WHERE u.fbActivo = 1 AND TRIM(IFNULL(u.fcCorreo,'')) <> '';
END$$


DELIMITER ;
