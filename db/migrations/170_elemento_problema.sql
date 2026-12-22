-- 170_elemento_problema.sql (petición 2026-12-22)
-- Ubicación = lugares (Oficina IT, Planning, Segundo piso, Comedor...). Lo que antes eran "ubicaciones"
-- como Techo, Paredes, Piso, Canal, Iluminación, Tablero/eléctrico y Otros pasa a un campo nuevo para
-- el solicitante: "¿Qué tiene el problema?" (catálogo general elementoproblema, igual para todas las sucursales).
--  * Tabla elementoproblema + CRUD (Catálogos → Elementos del problema).
--  * ticket.fiElementoId (opcional). Tickets existentes: se llena según el nombre de su ubicación.
--  * Se desactivan las ubicaciones con esos nombres que no tengan activos. "Baños" sigue como lugar
--    y además existe "Baño / sanitario" como elemento.
--  * sp_catalogo_combos agrega un conjunto al final; sp_ticket_crear recibe p_fiElementoId; sp_ticket_obtener lo devuelve.
-- Idempotente.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/170_elemento_problema.sql

SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS elementoproblema (
  fiId INT NOT NULL AUTO_INCREMENT,
  fcCodigo VARCHAR(30) NOT NULL,
  fcNombre VARCHAR(60) NOT NULL,
  fiOrden INT NOT NULL DEFAULT 0,
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fiCreadoPor INT NULL,
  fdModificado DATETIME NULL,
  fiModificadoPor INT NULL,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_elementoproblema_codigo (fcCodigo),
  KEY ix_elementoproblema_orden (fiOrden)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT IGNORE INTO elementoproblema (fcCodigo, fcNombre, fiOrden) VALUES
 ('TECHO','Techo',1), ('PAREDES','Paredes',2), ('PISO','Piso',3), ('CANAL','Canal / bajante',4),
 ('ILUMINACION','Iluminación',5), ('ELECTRICO','Tablero / eléctrico',6), ('TOMAS','Tomacorrientes / enchufes',7),
 ('BANO','Baño / sanitario',8), ('AGUA','Agua / tubería',9), ('PUERTAS','Puertas / cerraduras',10),
 ('VENTANAS','Ventanas / vidrios',11), ('AIRE','Aire acondicionado',12), ('PINTURA','Pintura',13),
 ('MOBILIARIO','Mobiliario (sillas, escritorios, estantes)',14), ('OTROS','Otros',99);

ALTER TABLE ticket
  ADD COLUMN IF NOT EXISTS fiElementoId INT NULL COMMENT '¿Qué tiene el problema? (elementoproblema)' AFTER fiActivoId;

SET @fk := (SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS
  WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'ticket' AND CONSTRAINT_NAME = 'fk_ticket_elementoproblema');
SET @sql := IF(@fk = 0,
  'ALTER TABLE ticket ADD CONSTRAINT fk_ticket_elementoproblema FOREIGN KEY (fiElementoId) REFERENCES elementoproblema (fiId)',
  'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- Equivalencia nombre de ubicación antigua → elemento (tabla derivada, sin tablas temporales).
UPDATE ticket t
JOIN ubicacion u ON u.fiId = t.fiUbicacionId
JOIN (
  SELECT 'Techo' AS n, 'TECHO' AS c UNION ALL SELECT 'Paredes','PAREDES' UNION ALL SELECT 'Piso','PISO'
  UNION ALL SELECT 'Canal','CANAL' UNION ALL SELECT 'Iluminación','ILUMINACION'
  UNION ALL SELECT 'Tablero / eléctrico','ELECTRICO' UNION ALL SELECT 'Otros','OTROS' UNION ALL SELECT 'Baños','BANO'
) m ON m.n = u.fcNombre
JOIN elementoproblema ep ON ep.fcCodigo = m.c
SET t.fiElementoId = ep.fiId
WHERE t.fiElementoId IS NULL;

-- Ya no son lugares: se desactivan si no tienen activos (los tickets viejos conservan su ubicación).
UPDATE ubicacion u
SET u.fbActivo = 0, u.fdModificado = NOW()
WHERE u.fbActivo = 1
  AND u.fcNombre IN ('Techo','Paredes','Piso','Canal','Iluminación','Tablero / eléctrico','Otros')
  AND NOT EXISTS (SELECT 1 FROM activo a WHERE a.fiUbicacionId = u.fiId AND a.fbActivo = 1);

DROP PROCEDURE IF EXISTS sp_catalogo_elementoproblema_listar;
DROP PROCEDURE IF EXISTS sp_catalogo_elementoproblema_obtener;
DROP PROCEDURE IF EXISTS sp_catalogo_elementoproblema_guardar;
DROP PROCEDURE IF EXISTS sp_catalogo_elementoproblema_activar;
DROP PROCEDURE IF EXISTS sp_catalogo_combos;
DROP PROCEDURE IF EXISTS sp_ticket_crear;
DROP PROCEDURE IF EXISTS sp_ticket_obtener;

DELIMITER $$
CREATE PROCEDURE sp_catalogo_elementoproblema_listar(IN p_fbSoloActivos TINYINT)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT m.fiId, m.fcCodigo, m.fcNombre, m.fiOrden, m.fbActivo, m.fdCreado, m.fdModificado
  FROM elementoproblema m
  WHERE (IFNULL(p_fbSoloActivos, 1) = 0 OR m.fbActivo = 1)
  ORDER BY m.fiOrden, m.fcNombre;
END$$

CREATE PROCEDURE sp_catalogo_elementoproblema_obtener(IN p_fiId INT)
proc: BEGIN
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM elementoproblema WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El elemento no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('elementoproblema', p_fiId) AS fjData;
  SELECT m.fiId, m.fcCodigo, m.fcNombre, m.fiOrden, m.fbActivo, m.fdCreado, m.fiCreadoPor, m.fdModificado, m.fiModificadoPor
  FROM elementoproblema m WHERE m.fiId = p_fiId;
END$$

CREATE PROCEDURE sp_catalogo_elementoproblema_guardar(
  IN p_fiId INT, IN p_fcCodigo VARCHAR(30), IN p_fcNombre VARCHAR(60), IN p_fiOrden INT, IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el elemento' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  IF TRIM(IFNULL(p_fcCodigo,'')) = '' THEN SELECT 400 AS fiCodigo, 'El código es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF TRIM(IFNULL(p_fcNombre,'')) = '' THEN SELECT 400 AS fiCodigo, 'El nombre es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  START TRANSACTION;
  IF p_fiId IS NULL OR p_fiId <= 0 THEN
    IF EXISTS (SELECT 1 FROM elementoproblema WHERE fcCodigo = p_fcCodigo) THEN
      ROLLBACK; SELECT 409 AS fiCodigo, 'Ya existe un elemento con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    INSERT INTO elementoproblema (fcCodigo, fcNombre, fiOrden, fiCreadoPor, fbActivo)
    VALUES (TRIM(p_fcCodigo), TRIM(p_fcNombre), IFNULL(p_fiOrden,0), p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID(); COMMIT;
    SELECT 201 AS fiCodigo, 'Elemento creado correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('elementoproblema', v_id) AS fjData;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM elementoproblema WHERE fiId = p_fiId) THEN
      ROLLBACK; SELECT 404 AS fiCodigo, 'El elemento no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM elementoproblema WHERE fcCodigo = p_fcCodigo AND fiId <> p_fiId) THEN
      ROLLBACK; SELECT 409 AS fiCodigo, 'Ya existe un elemento con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    UPDATE elementoproblema SET fcCodigo = TRIM(p_fcCodigo), fcNombre = TRIM(p_fcNombre), fiOrden = IFNULL(p_fiOrden,0),
      fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId WHERE fiId = p_fiId;
    SET v_id = p_fiId; COMMIT;
    SELECT 200 AS fiCodigo, 'Elemento guardado correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('elementoproblema', v_id) AS fjData;
  END IF;
END$$

CREATE PROCEDURE sp_catalogo_elementoproblema_activar(IN p_fiId INT, IN p_fbActivo TINYINT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al actualizar el elemento' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM elementoproblema WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El elemento no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  START TRANSACTION;
  UPDATE elementoproblema SET fbActivo = IF(IFNULL(p_fbActivo,0)=1,1,0), fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId WHERE fiId = p_fiId;
  COMMIT;
  SELECT 200 AS fiCodigo, IF(IFNULL(p_fbActivo,0)=1,'Elemento activado correctamente','Elemento desactivado correctamente') AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('elementoproblema', p_fiId) AS fjData;
END$$

CREATE PROCEDURE sp_catalogo_combos()
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT r.fiId, r.fcCodigo, r.fcNombre FROM region r WHERE r.fbActivo = 1 ORDER BY r.fcNombre;
  SELECT s.fiId, s.fcCodigo, s.fcNombre, s.fcTipo, s.fiRegionId FROM sucursal s WHERE s.fbActivo = 1
    AND NOT EXISTS (SELECT 1 FROM montacargassucursal ms WHERE ms.fiSucursalId = s.fiId AND ms.fbSoloMontacargas = 1)
  ORDER BY s.fcNombre;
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
  -- Mig 170: "¿Qué tiene el problema?"
  SELECT ep.fiId, ep.fcCodigo, ep.fcNombre, ep.fiOrden FROM elementoproblema ep WHERE ep.fbActivo = 1 ORDER BY ep.fiOrden, ep.fcNombre;
END$$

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
  IN p_fdFechaSugerida DATETIME,
  IN p_fiElementoId INT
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
  DECLARE v_elemId INT;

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

  SET v_elemId = NULL;
  IF p_fiElementoId IS NOT NULL AND p_fiElementoId > 0 THEN
    IF NOT EXISTS (SELECT 1 FROM elementoproblema WHERE fiId = p_fiElementoId AND fbActivo = 1) THEN
      SELECT 400 AS fiCodigo, 'El elemento del problema no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    SET v_elemId = p_fiElementoId;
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
    fiSucursalId, fiAreaId, fiDepartamentoId, fiEdificioId, fiUbicacionId, fcUbicacionDetalle, fiActivoId, fiElementoId,
    fiTipoMantenimientoId, fiCategoriaId, fiPrioridadId,
    fcDescripcion, fdFechaSugerida, fiEstadoId, fbReincidencia, fiTicketReincidenteId,
    fdLimiteRespuesta, fdLimiteSolucion, fiCreadoPor, fbActivo
  ) VALUES (
    v_numero, NOW(), p_fiUsuarioId, v_nombre, v_cargo, v_correo, v_tel,
    p_fiSucursalId, v_areaId, v_deptoId, v_edifId, v_ubiId,
    NULLIF(TRIM(p_fcUbicacionDetalle),''),
    IF(p_fiActivoId IS NULL OR p_fiActivoId <= 0, NULL, p_fiActivoId), v_elemId,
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
         t.fiElementoId, ep.fcNombre AS fcElementoNombre,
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
         t.fdEnvioCompras, t.fdOrdenCompra,
         CASE
           WHEN t.fdEnvioCompras IS NOT NULL AND t.fdOrdenCompra IS NOT NULL
             THEN TIMESTAMPDIFF(MINUTE, t.fdEnvioCompras, t.fdOrdenCompra)
           ELSE NULL
         END AS fiMinutosCompras,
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
  LEFT JOIN elementoproblema ep ON ep.fiId = t.fiElementoId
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

  SELECT ps.fiId, ps.fiPresupuestoId, ps.fiNivel, ps.fcNivelNombre, ps.fnMonto, ps.fcAccion, ps.fcComentario,
         ps.fiUsuarioId, us.fcNombre AS fcUsuarioNombre, ps.fdFecha
  FROM ticketpresupuestopaso ps
  LEFT JOIN usuario us ON us.fiId = ps.fiUsuarioId
  WHERE ps.fiTicketId = p_fiTicketId
  ORDER BY ps.fdFecha ASC, ps.fiId ASC;

  SELECT n.fiNivel, n.fcNombre, n.fiRolId, r.fcCodigo AS fcRolCodigo, n.fiUsuarioId, un.fcNombre AS fcUsuarioNombre,
         fn_presupuesto_nivel_limite(n.fiNivel) AS fnMontoLimite,
         IF(fn_presupuesto_nivel_siguiente(n.fiNivel) IS NULL, 1, 0) AS fbUltimo
  FROM presupuestonivel n
  LEFT JOIN rol r ON r.fiId = n.fiRolId
  LEFT JOIN usuario un ON un.fiId = n.fiUsuarioId
  WHERE n.fbActivo = 1 AND (n.fiRolId IS NOT NULL OR n.fiUsuarioId IS NOT NULL)
  ORDER BY n.fiNivel;
END$$
DELIMITER ;

CALL sp_migracion_registrar(170, '170_elemento_problema');
