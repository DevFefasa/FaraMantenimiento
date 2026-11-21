-- 122_ticket_crear_ubicacion_tres_niveles.sql
-- Formulario crear ticket + listado (fm-cursor2):
--  - Ubicación en 3 niveles: sucursal → edificio → ubicación interna
--  - Prioridad y categoría opcionales al crear (prioridad NULL; SLA sin límites hasta evaluar)
--  - Tipo CORRECTIVO por defecto en sp_ticket_crear si no se envía uno válido
--  - Listado: columna fiDiasAbierto; LEFT JOIN prioridad/categoría
-- Idempotente. No toca sp_ticket_obtener.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/122_ticket_crear_ubicacion_tres_niveles.sql

SET NAMES utf8mb4;

-- ---------------------------------------------------------------------------
-- 1) Tabla edificio (nivel intermedio)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS edificio (
  fiId INT NOT NULL AUTO_INCREMENT,
  fcCodigo VARCHAR(40) NOT NULL,
  fcNombre VARCHAR(150) NOT NULL,
  fcTipo VARCHAR(20) NOT NULL COMMENT 'TIENDA, BODEGA, OFICINA, FABRICA, APARTAMENTO',
  fiSucursalId INT NOT NULL,
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fiCreadoPor INT NULL,
  fdModificado DATETIME NULL,
  fiModificadoPor INT NULL,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_edificio_codigo (fcCodigo),
  KEY ix_edificio_sucursal (fiSucursalId),
  KEY ix_edificio_tipo (fcTipo),
  KEY ix_edificio_activo (fbActivo),
  CONSTRAINT fk_edificio_sucursal FOREIGN KEY (fiSucursalId) REFERENCES sucursal (fiId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------------
-- 2) ubicacion.fiEdificioId + ticket.fiEdificioId; prioridad/categoría NULL
-- ---------------------------------------------------------------------------
ALTER TABLE ubicacion
  ADD COLUMN IF NOT EXISTS fiEdificioId INT NULL COMMENT 'Edificio (tienda/bodega/oficina/fábrica/apartamento)' AFTER fiSucursalId;

SET @fk_ubi_ed := (
  SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS
  WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'ubicacion' AND CONSTRAINT_NAME = 'fk_ubicacion_edificio'
);
SET @sql := IF(@fk_ubi_ed = 0,
  'ALTER TABLE ubicacion ADD CONSTRAINT fk_ubicacion_edificio FOREIGN KEY (fiEdificioId) REFERENCES edificio (fiId)',
  'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

ALTER TABLE ticket
  ADD COLUMN IF NOT EXISTS fiEdificioId INT NULL COMMENT 'Edificio del ticket (3 niveles)' AFTER fiSucursalId;

SET @fk_tk_ed := (
  SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS
  WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'ticket' AND CONSTRAINT_NAME = 'fk_ticket_edificio'
);
SET @sql := IF(@fk_tk_ed = 0,
  'ALTER TABLE ticket ADD CONSTRAINT fk_ticket_edificio FOREIGN KEY (fiEdificioId) REFERENCES edificio (fiId)',
  'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

ALTER TABLE ticket MODIFY COLUMN fiPrioridadId INT NULL;
ALTER TABLE ticket MODIFY COLUMN fiCategoriaId INT NULL;
ALTER TABLE ticket MODIFY COLUMN fcDescripcion TEXT NOT NULL;

-- ---------------------------------------------------------------------------
-- 3) Semilla de edificios por sucursal (sin perder ubicaciones existentes)
-- ---------------------------------------------------------------------------
INSERT IGNORE INTO edificio (fcCodigo, fcNombre, fcTipo, fiSucursalId, fbActivo)
SELECT CONCAT(s.fcCodigo, '_TIENDA'), 'Tienda', 'TIENDA', s.fiId, 1
FROM sucursal s
WHERE s.fbActivo = 1
  AND s.fcCodigo NOT LIKE 'PLANTA_%'
  AND s.fcCodigo NOT LIKE '%_CASA_%'
  AND s.fcCodigo NOT IN ('OFICINA_CENTRAL');

INSERT IGNORE INTO edificio (fcCodigo, fcNombre, fcTipo, fiSucursalId, fbActivo)
SELECT CONCAT(s.fcCodigo, '_BODEGA'), 'Bodega', 'BODEGA', s.fiId, 1
FROM sucursal s
WHERE s.fbActivo = 1
  AND s.fcCodigo NOT LIKE '%_CASA_%';

INSERT IGNORE INTO edificio (fcCodigo, fcNombre, fcTipo, fiSucursalId, fbActivo)
SELECT CONCAT(s.fcCodigo, '_OFICINA'), 'Oficina', 'OFICINA', s.fiId, 1
FROM sucursal s
WHERE s.fbActivo = 1;

INSERT IGNORE INTO edificio (fcCodigo, fcNombre, fcTipo, fiSucursalId, fbActivo)
SELECT CONCAT(s.fcCodigo, '_FABRICA'), 'Fábrica', 'FABRICA', s.fiId, 1
FROM sucursal s
WHERE s.fbActivo = 1 AND s.fcCodigo LIKE 'PLANTA_%';

INSERT IGNORE INTO edificio (fcCodigo, fcNombre, fcTipo, fiSucursalId, fbActivo)
SELECT CONCAT(s.fcCodigo, '_APARTAMENTO'), 'Apartamento', 'APARTAMENTO', s.fiId, 1
FROM sucursal s
WHERE s.fbActivo = 1 AND s.fcCodigo LIKE '%_CASA_%';

UPDATE ubicacion u
INNER JOIN sucursal s ON s.fiId = u.fiSucursalId
INNER JOIN edificio e ON e.fiSucursalId = s.fiId
  AND e.fcTipo = CASE
    WHEN s.fcCodigo LIKE 'PLANTA_%' THEN 'FABRICA'
    WHEN s.fcCodigo LIKE '%_CASA_%' THEN 'APARTAMENTO'
    WHEN s.fcCodigo = 'OFICINA_CENTRAL' THEN 'OFICINA'
    ELSE 'TIENDA'
  END
SET u.fiEdificioId = e.fiId
WHERE u.fiEdificioId IS NULL;

INSERT IGNORE INTO ubicacion (fcCodigo, fcNombre, fiSucursalId, fiEdificioId, fbActivo)
SELECT CONCAT(e.fcCodigo, '_', i.fcClave), i.fcNombre, e.fiSucursalId, e.fiId, 1
FROM edificio e
CROSS JOIN (
  SELECT 'TECHO' AS fcClave, 'Techo' AS fcNombre UNION ALL
  SELECT 'CANAL', 'Canal' UNION ALL
  SELECT 'BANOS', 'Baños' UNION ALL
  SELECT 'PISO', 'Piso' UNION ALL
  SELECT 'PAREDES', 'Paredes' UNION ALL
  SELECT 'ILUMINACION', 'Iluminación' UNION ALL
  SELECT 'ELECTRICO', 'Tablero / eléctrico' UNION ALL
  SELECT 'OTROS', 'Otros'
) i
WHERE e.fbActivo = 1;

-- ---------------------------------------------------------------------------
-- 4) sp_catalogo_combos: edificios + fiEdificioId en ubicaciones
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
END$$
DELIMITER ;

-- ---------------------------------------------------------------------------
-- 5) sp_ticket_crear
-- ---------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_ticket_crear;
DELIMITER $$
CREATE PROCEDURE sp_ticket_crear(
  IN p_fiUsuarioId INT,
  IN p_fiSucursalId INT,
  IN p_fiEdificioId INT,
  IN p_fiUbicacionId INT,
  IN p_fcUbicacionDetalle VARCHAR(250),
  IN p_fiActivoId INT,
  IN p_fiTipoMantenimientoId INT,
  IN p_fiCategoriaId INT,
  IN p_fiPrioridadId INT,
  IN p_fcDescripcion TEXT,
  IN p_fdFechaSugerida DATETIME
)
proc: BEGIN
  DECLARE v_prefijo VARCHAR(20) DEFAULT 'TK';
  DECLARE v_anio INT;
  DECLARE v_ult INT DEFAULT 0;
  DECLARE v_numero VARCHAR(30);
  DECLARE v_estadoId INT;
  DECLARE v_estadoCodigo VARCHAR(30);
  DECLARE v_requiereAprob TINYINT DEFAULT 1;
  DECLARE v_requiereFecha TINYINT DEFAULT 0;
  DECLARE v_horasResp INT;
  DECLARE v_horasSol INT;
  DECLARE v_diasReinc INT DEFAULT 90;
  DECLARE v_ticketId INT;
  DECLARE v_histId INT;
  DECLARE v_reincId INT;
  DECLARE v_nombre VARCHAR(150);
  DECLARE v_cargo VARCHAR(100);
  DECLARE v_correo VARCHAR(150);
  DECLARE v_tel VARCHAR(40);
  DECLARE v_areaId INT;
  DECLARE v_deptoId INT;
  DECLARE v_limResp DATETIME;
  DECLARE v_limSol DATETIME;
  DECLARE v_tipoId INT;
  DECLARE v_catId INT;
  DECLARE v_prioId INT;
  DECLARE v_edifId INT;
  DECLARE v_ubiId INT;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al crear el ticket' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF p_fiUsuarioId IS NULL OR p_fiUsuarioId <= 0 THEN
    SELECT 400 AS fiCodigo, 'El solicitante es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM usuario WHERE fiId = p_fiUsuarioId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El solicitante no existe o está inactivo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR NOT EXISTS (SELECT 1 FROM sucursal WHERE fiId = p_fiSucursalId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La sucursal no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF TRIM(IFNULL(p_fcDescripcion,'')) = '' THEN
    SELECT 400 AS fiCodigo, 'La descripción es obligatoria' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SET v_tipoId = NULL;
  IF p_fiTipoMantenimientoId IS NOT NULL AND p_fiTipoMantenimientoId > 0 THEN
    SELECT fiId INTO v_tipoId FROM tipomantenimiento WHERE fiId = p_fiTipoMantenimientoId AND fbActivo = 1 LIMIT 1;
  END IF;
  IF v_tipoId IS NULL THEN
    SELECT fiId INTO v_tipoId FROM tipomantenimiento WHERE fcCodigo = 'CORRECTIVO' AND fbActivo = 1 LIMIT 1;
  END IF;
  IF v_tipoId IS NULL THEN
    SELECT 500 AS fiCodigo, 'No está configurado el tipo Correctivo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SET v_catId = NULL;
  IF p_fiCategoriaId IS NOT NULL AND p_fiCategoriaId > 0 THEN
    IF NOT EXISTS (SELECT 1 FROM categoria WHERE fiId = p_fiCategoriaId AND fbActivo = 1) THEN
      SELECT 400 AS fiCodigo, 'La categoría no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    SET v_catId = p_fiCategoriaId;
  END IF;

  SET v_prioId = NULL;
  SET v_horasResp = NULL;
  SET v_horasSol = NULL;
  SET v_limResp = NULL;
  SET v_limSol = NULL;
  IF p_fiPrioridadId IS NOT NULL AND p_fiPrioridadId > 0 THEN
    IF NOT EXISTS (SELECT 1 FROM prioridad WHERE fiId = p_fiPrioridadId AND fbActivo = 1) THEN
      SELECT 400 AS fiCodigo, 'La prioridad no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    SET v_prioId = p_fiPrioridadId;
    SELECT fiHorasRespuesta, fiHorasSolucion INTO v_horasResp, v_horasSol FROM prioridad WHERE fiId = v_prioId;
    SET v_limResp = DATE_ADD(NOW(), INTERVAL v_horasResp HOUR);
    SET v_limSol = DATE_ADD(NOW(), INTERVAL v_horasSol HOUR);
  END IF;

  SET v_edifId = NULL;
  IF p_fiEdificioId IS NOT NULL AND p_fiEdificioId > 0 THEN
    IF NOT EXISTS (SELECT 1 FROM edificio WHERE fiId = p_fiEdificioId AND fiSucursalId = p_fiSucursalId AND fbActivo = 1) THEN
      SELECT 400 AS fiCodigo, 'El edificio no es válido para la sucursal' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    SET v_edifId = p_fiEdificioId;
  END IF;

  SET v_ubiId = NULL;
  IF p_fiUbicacionId IS NOT NULL AND p_fiUbicacionId > 0 THEN
    IF NOT EXISTS (
      SELECT 1 FROM ubicacion
      WHERE fiId = p_fiUbicacionId AND fiSucursalId = p_fiSucursalId AND fbActivo = 1
        AND (v_edifId IS NULL OR fiEdificioId IS NULL OR fiEdificioId = v_edifId)
    ) THEN
      SELECT 400 AS fiCodigo, 'La ubicación no es válida para la sucursal/edificio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    SET v_ubiId = p_fiUbicacionId;
    IF v_edifId IS NULL THEN
      SELECT fiEdificioId INTO v_edifId FROM ubicacion WHERE fiId = v_ubiId;
    END IF;
  END IF;

  IF p_fiActivoId IS NOT NULL AND p_fiActivoId > 0 THEN
    IF NOT EXISTS (SELECT 1 FROM activo WHERE fiId = p_fiActivoId AND fiSucursalId = p_fiSucursalId AND fbActivo = 1) THEN
      SELECT 400 AS fiCodigo, 'El activo no es válido para la sucursal' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
  END IF;

  SELECT fbRequiereAprobacion, fbRequiereFechaSugerida INTO v_requiereAprob, v_requiereFecha
  FROM tipomantenimiento WHERE fiId = v_tipoId;

  IF v_requiereFecha = 1 AND p_fdFechaSugerida IS NULL THEN
    SELECT 400 AS fiCodigo, 'La fecha sugerida es obligatoria para este tipo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT fcNombre, fcCargo, fcCorreo, fcTelefono, fiAreaId, fiDepartamentoId
  INTO v_nombre, v_cargo, v_correo, v_tel, v_areaId, v_deptoId
  FROM usuario WHERE fiId = p_fiUsuarioId;

  SELECT IFNULL(NULLIF(TRIM(fcValor),''),'TK') INTO v_prefijo FROM parametro WHERE fcClave = 'PREFIJO_TICKET' AND fbActivo = 1 LIMIT 1;
  SELECT CAST(IFNULL(NULLIF(TRIM(fcValor),''),'90') AS UNSIGNED) INTO v_diasReinc FROM parametro WHERE fcClave = 'DIAS_REINCIDENCIA' AND fbActivo = 1 LIMIT 1;

  IF v_requiereAprob = 0 THEN
    SET v_estadoCodigo = 'ASIGNADO';
  ELSE
    SET v_estadoCodigo = 'RECIBIDO';
  END IF;
  SELECT fiId INTO v_estadoId FROM estado WHERE fcCodigo = v_estadoCodigo AND fbActivo = 1 LIMIT 1;
  IF v_estadoId IS NULL THEN
    SELECT 500 AS fiCodigo, 'No está configurado el estado inicial del ticket' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SET v_anio = YEAR(NOW());
  SET v_reincId = NULL;

  IF p_fiActivoId IS NOT NULL AND p_fiActivoId > 0 AND v_catId IS NOT NULL THEN
    SELECT t.fiId INTO v_reincId
    FROM ticket t
    INNER JOIN estado e ON e.fiId = t.fiEstadoId
    WHERE t.fiActivoId = p_fiActivoId
      AND t.fiCategoriaId = v_catId
      AND t.fbActivo = 1
      AND e.fcCodigo <> 'RECHAZADO'
      AND t.fdFechaIngreso >= DATE_SUB(NOW(), INTERVAL v_diasReinc DAY)
    ORDER BY t.fdFechaIngreso DESC
    LIMIT 1;
  END IF;

  START TRANSACTION;

  INSERT INTO ticketsecuencia (fiAnio, fiUltimo)
  VALUES (v_anio, 0)
  ON DUPLICATE KEY UPDATE fiAnio = fiAnio;

  SELECT fiUltimo INTO v_ult FROM ticketsecuencia WHERE fiAnio = v_anio FOR UPDATE;
  SET v_ult = IFNULL(v_ult, 0) + 1;
  UPDATE ticketsecuencia SET fiUltimo = v_ult WHERE fiAnio = v_anio;
  SET v_numero = CONCAT(v_prefijo, '-', v_anio, '-', LPAD(v_ult, 6, '0'));

  INSERT INTO ticket (
    fcNumero, fdFechaIngreso, fiSolicitanteId, fcSolicitanteNombre, fcCargo, fcCorreo, fcTelefono,
    fiSucursalId, fiAreaId, fiDepartamentoId, fiEdificioId, fiUbicacionId, fcUbicacionDetalle, fiActivoId,
    fiTipoMantenimientoId, fiCategoriaId, fiPrioridadId,
    fcDescripcion, fdFechaSugerida, fiEstadoId, fbReincidencia, fiTicketReincidenteId,
    fdLimiteRespuesta, fdLimiteSolucion, fiCreadoPor, fbActivo
  ) VALUES (
    v_numero, NOW(), p_fiUsuarioId, v_nombre, v_cargo, v_correo, v_tel,
    p_fiSucursalId, v_areaId, v_deptoId, v_edifId, v_ubiId,
    NULLIF(TRIM(p_fcUbicacionDetalle),''),
    IF(p_fiActivoId IS NULL OR p_fiActivoId <= 0, NULL, p_fiActivoId),
    v_tipoId, v_catId, v_prioId,
    TRIM(p_fcDescripcion), p_fdFechaSugerida, v_estadoId,
    IF(v_reincId IS NULL, 0, 1), v_reincId,
    v_limResp, v_limSol, p_fiUsuarioId, 1
  );
  SET v_ticketId = LAST_INSERT_ID();

  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (v_ticketId, NULL, v_estadoId, 'Ticket creado', p_fiUsuarioId, NOW());
  SET v_histId = LAST_INSERT_ID();

  COMMIT;

  SELECT 201 AS fiCodigo, 'Ticket creado correctamente' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', v_ticketId, 'ticketestado', JSON_ARRAY(v_histId), 'numero', v_numero, 'reincidencia', IF(v_reincId IS NULL, 0, 1)) AS fjData;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------------
-- 6) sp_ticket_listar_vista: fiDiasAbierto + LEFT JOIN prioridad/categoría
-- ---------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_ticket_listar_vista;
DELIMITER $$
CREATE PROCEDURE sp_ticket_listar_vista(
  IN p_fcVista VARCHAR(20),
  IN p_fiUsuarioId INT,
  IN p_fiEstadoId INT,
  IN p_fcEstadoCodigo VARCHAR(30),
  IN p_fiSucursalId INT,
  IN p_fiPrioridadId INT,
  IN p_fiTipoMantenimientoId INT,
  IN p_fiCategoriaId INT,
  IN p_fcTipoResponsable VARCHAR(20),
  IN p_fiTecnicoId INT,
  IN p_fiProveedorId INT,
  IN p_fdDesde DATETIME,
  IN p_fdHasta DATETIME,
  IN p_fcTexto VARCHAR(200),
  IN p_fbSoloAbiertos TINYINT,
  IN p_fiPagina INT,
  IN p_fiTamano INT
)
proc: BEGIN
  DECLARE v_vista VARCHAR(20);
  DECLARE v_offset INT DEFAULT 0;
  DECLARE v_tam INT DEFAULT 20;
  DECLARE v_pag INT DEFAULT 1;
  DECLARE v_total INT DEFAULT 0;
  DECLARE v_ok TINYINT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al listar tickets' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SET v_vista = LOWER(TRIM(IFNULL(p_fcVista, '')));
  IF v_vista NOT IN ('creados', 'asignados', 'equipo', 'aprobar', 'atender', 'todos') THEN
    SELECT 400 AS fiCodigo, 'Vista de tickets no válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fiUsuarioId IS NULL OR NOT EXISTS (SELECT 1 FROM usuario WHERE fiId = p_fiUsuarioId AND fbActivo = 1) THEN
    SELECT 403 AS fiCodigo, 'Usuario no válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SET v_ok = CASE v_vista
    WHEN 'aprobar' THEN fn_usuario_tiene_permiso(p_fiUsuarioId, 'TICKET_APROBACION')
    WHEN 'atender' THEN fn_usuario_tiene_permiso(p_fiUsuarioId, 'TICKET_BANDEJA')
    WHEN 'todos' THEN fn_usuario_tiene_permiso(p_fiUsuarioId, 'TICKET_TODOS')
    ELSE 1 END;
  IF v_ok = 0 THEN
    SELECT 403 AS fiCodigo, 'No tiene permiso para esta vista de tickets' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SET v_pag = IF(p_fiPagina IS NULL OR p_fiPagina < 1, 1, IF(p_fiPagina > 100000, 100000, p_fiPagina));
  SET v_tam = IF(p_fiTamano IS NULL OR p_fiTamano < 1, 20, IF(p_fiTamano > 200, 200, p_fiTamano));
  SET v_offset = (v_pag - 1) * v_tam;

  SELECT COUNT(*) INTO v_total
  FROM ticket t
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  LEFT JOIN tecnico tv ON tv.fiId = t.fiTecnicoId
  WHERE t.fbActivo = 1
    AND (   (v_vista = 'creados'   AND t.fiSolicitanteId = p_fiUsuarioId)
         OR (v_vista = 'asignados' AND tv.fiUsuarioId = p_fiUsuarioId)
         OR (v_vista = 'equipo'    AND fn_usuario_es_subordinado(t.fiSolicitanteId, p_fiUsuarioId) = 1)
         OR (v_vista = 'aprobar'   AND e.fcCodigo = 'EN_EVALUACION')
         OR v_vista IN ('atender', 'todos'))
    AND (p_fiEstadoId IS NULL OR p_fiEstadoId <= 0 OR t.fiEstadoId = p_fiEstadoId)
    AND (p_fcEstadoCodigo IS NULL OR TRIM(p_fcEstadoCodigo) = '' OR e.fcCodigo = UPPER(TRIM(p_fcEstadoCodigo)))
    AND (p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR t.fiSucursalId = p_fiSucursalId)
    AND (p_fiPrioridadId IS NULL OR p_fiPrioridadId <= 0 OR t.fiPrioridadId = p_fiPrioridadId)
    AND (p_fiTipoMantenimientoId IS NULL OR p_fiTipoMantenimientoId <= 0 OR t.fiTipoMantenimientoId = p_fiTipoMantenimientoId)
    AND (p_fiCategoriaId IS NULL OR p_fiCategoriaId <= 0 OR t.fiCategoriaId = p_fiCategoriaId)
    AND (p_fcTipoResponsable IS NULL OR TRIM(p_fcTipoResponsable) = '' OR t.fcTipoResponsable = UPPER(TRIM(p_fcTipoResponsable)))
    AND (p_fiTecnicoId IS NULL OR p_fiTecnicoId <= 0 OR t.fiTecnicoId = p_fiTecnicoId)
    AND (p_fiProveedorId IS NULL OR p_fiProveedorId <= 0 OR t.fiProveedorId = p_fiProveedorId)
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso <= p_fdHasta)
    AND (IFNULL(p_fbSoloAbiertos,0) = 0 OR e.fbFinal = 0)
    AND (p_fcTexto IS NULL OR TRIM(p_fcTexto) = '' OR t.fcNumero LIKE CONCAT('%', TRIM(p_fcTexto), '%')
         OR t.fcDescripcion LIKE CONCAT('%', TRIM(p_fcTexto), '%')
         OR t.fcSolicitanteNombre LIKE CONCAT('%', TRIM(p_fcTexto), '%'));

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('total', v_total, 'pagina', v_pag, 'tamano', v_tam, 'vista', v_vista) AS fjData;

  SELECT t.fiId, t.fcNumero, t.fdFechaIngreso, t.fiSolicitanteId, t.fcSolicitanteNombre,
         t.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         t.fiTipoMantenimientoId, tm.fcNombre AS fcTipoNombre,
         t.fiCategoriaId, c.fcNombre AS fcCategoriaNombre,
         t.fiPrioridadId, p.fcNombre AS fcPrioridadNombre, p.fcCodigo AS fcPrioridadCodigo, p.fcColor AS fcPrioridadColor,
         t.fiEstadoId, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre, e.fcColor AS fcEstadoColor, e.fbFinal,
         t.fcTipoResponsable, t.fiTecnicoId, tec.fcNombre AS fcTecnicoNombre,
         t.fiProveedorId, t.fcProveedorSapCodigo, t.fcProveedorSapNombre,
         COALESCE(NULLIF(TRIM(t.fcProveedorSapNombre), ''), pr.fcNombre) AS fcProveedorNombre,
         t.fbReincidencia, t.fdLimiteRespuesta, t.fdLimiteSolucion, t.fdResuelto, t.fdCerrado,
         t.fbSlaRespuestaCumplido, t.fbSlaSolucionCumplido,
         LEFT(t.fcDescripcion, 160) AS fcDescripcionCorta,
         CASE
           WHEN e.fbFinal = 1 OR e.fcCodigo IN ('CERRADO','RECHAZADO','VALIDADO') THEN NULL
           ELSE GREATEST(0, DATEDIFF(CURDATE(), DATE(t.fdFechaIngreso)))
         END AS fiDiasAbierto,
         CASE
           WHEN e.fbFinal = 1 OR e.fcCodigo IN ('CERRADO','RECHAZADO','VALIDADO') THEN 'GRIS'
           WHEN t.fdLimiteSolucion IS NULL THEN 'VERDE'
           WHEN NOW() > t.fdLimiteSolucion THEN 'ROJO'
           WHEN TIMESTAMPDIFF(SECOND, t.fdFechaIngreso, NOW()) >=
                0.75 * TIMESTAMPDIFF(SECOND, t.fdFechaIngreso, t.fdLimiteSolucion) THEN 'AMARILLO'
           ELSE 'VERDE'
         END AS fcSemaforoSla
  FROM ticket t
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  INNER JOIN tipomantenimiento tm ON tm.fiId = t.fiTipoMantenimientoId
  LEFT JOIN categoria c ON c.fiId = t.fiCategoriaId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  LEFT JOIN tecnico tec ON tec.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
  WHERE t.fbActivo = 1
    AND (   (v_vista = 'creados'   AND t.fiSolicitanteId = p_fiUsuarioId)
         OR (v_vista = 'asignados' AND tec.fiUsuarioId = p_fiUsuarioId)
         OR (v_vista = 'equipo'    AND fn_usuario_es_subordinado(t.fiSolicitanteId, p_fiUsuarioId) = 1)
         OR (v_vista = 'aprobar'   AND e.fcCodigo = 'EN_EVALUACION')
         OR v_vista IN ('atender', 'todos'))
    AND (p_fiEstadoId IS NULL OR p_fiEstadoId <= 0 OR t.fiEstadoId = p_fiEstadoId)
    AND (p_fcEstadoCodigo IS NULL OR TRIM(p_fcEstadoCodigo) = '' OR e.fcCodigo = UPPER(TRIM(p_fcEstadoCodigo)))
    AND (p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR t.fiSucursalId = p_fiSucursalId)
    AND (p_fiPrioridadId IS NULL OR p_fiPrioridadId <= 0 OR t.fiPrioridadId = p_fiPrioridadId)
    AND (p_fiTipoMantenimientoId IS NULL OR p_fiTipoMantenimientoId <= 0 OR t.fiTipoMantenimientoId = p_fiTipoMantenimientoId)
    AND (p_fiCategoriaId IS NULL OR p_fiCategoriaId <= 0 OR t.fiCategoriaId = p_fiCategoriaId)
    AND (p_fcTipoResponsable IS NULL OR TRIM(p_fcTipoResponsable) = '' OR t.fcTipoResponsable = UPPER(TRIM(p_fcTipoResponsable)))
    AND (p_fiTecnicoId IS NULL OR p_fiTecnicoId <= 0 OR t.fiTecnicoId = p_fiTecnicoId)
    AND (p_fiProveedorId IS NULL OR p_fiProveedorId <= 0 OR t.fiProveedorId = p_fiProveedorId)
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso <= p_fdHasta)
    AND (IFNULL(p_fbSoloAbiertos,0) = 0 OR e.fbFinal = 0)
    AND (p_fcTexto IS NULL OR TRIM(p_fcTexto) = '' OR t.fcNumero LIKE CONCAT('%', TRIM(p_fcTexto), '%')
         OR t.fcDescripcion LIKE CONCAT('%', TRIM(p_fcTexto), '%')
         OR t.fcSolicitanteNombre LIKE CONCAT('%', TRIM(p_fcTexto), '%'))
  ORDER BY t.fdFechaIngreso DESC, t.fiId DESC
  LIMIT v_tam OFFSET v_offset;
END$$
DELIMITER ;
