-- 114 (petición 2026-11-17):
--  * Catálogo "Medida" (unidadmedida) para materiales: Unidad, Caja, Bolsa... (CRUD en Catálogos → Medidas).
--  * Catálogo "Tipo de responsable" (tiporesponsable): INTERNO / PROVEEDOR. Los códigos los usa el flujo
--    (técnico interno vs. proveedor SAP); nombre, descripción, orden y activo se pueden cambiar en BD.
--  * sp_catalogo_combos agrega 2 conjuntos al final: tipos de responsable y medidas.
--  * sp_ticket_asignar: valida el tipo contra el catálogo y mensajes más claros (sin "proveedor SAP válido").
-- Idempotente.

CREATE TABLE IF NOT EXISTS unidadmedida (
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
  UNIQUE KEY uk_unidadmedida_codigo (fcCodigo),
  KEY ix_unidadmedida_orden (fiOrden)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT IGNORE INTO unidadmedida (fcCodigo, fcNombre, fiOrden) VALUES
 ('UNIDAD','Unidad',1), ('CAJA','Caja',2), ('BOLSA','Bolsa',3), ('PAQUETE','Paquete',4),
 ('ROLLO','Rollo',5), ('JUEGO','Juego',6), ('PAR','Par',7), ('METRO','Metro',8), ('PIE','Pie',9),
 ('LITRO','Litro',10), ('GALON','Galón',11), ('CUBETA','Cubeta',12), ('LIBRA','Libra',13),
 ('KILOGRAMO','Kilogramo',14), ('SACO','Saco',15);

CREATE TABLE IF NOT EXISTS tiporesponsable (
  fiId INT NOT NULL AUTO_INCREMENT,
  fcCodigo VARCHAR(20) NOT NULL,
  fcNombre VARCHAR(60) NOT NULL,
  fcDescripcion VARCHAR(200) NULL,
  fiOrden INT NOT NULL DEFAULT 0,
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_tiporesponsable_codigo (fcCodigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT IGNORE INTO tiporesponsable (fcCodigo, fcNombre, fcDescripcion, fiOrden) VALUES
 ('INTERNO','Técnico interno','Lo hace personal de mantenimiento de FEFASA',1),
 ('PROVEEDOR','Proveedor externo','Lo hace una empresa contratada (proveedor de SAP)',2);

DROP PROCEDURE IF EXISTS sp_catalogo_unidadmedida_listar;
DROP PROCEDURE IF EXISTS sp_catalogo_unidadmedida_obtener;
DROP PROCEDURE IF EXISTS sp_catalogo_unidadmedida_guardar;
DROP PROCEDURE IF EXISTS sp_catalogo_unidadmedida_activar;
DELIMITER $$
CREATE PROCEDURE sp_catalogo_unidadmedida_listar(IN p_fbSoloActivos TINYINT)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT m.fiId, m.fcCodigo, m.fcNombre, m.fiOrden, m.fbActivo, m.fdCreado, m.fdModificado
  FROM unidadmedida m
  WHERE (IFNULL(p_fbSoloActivos, 1) = 0 OR m.fbActivo = 1)
  ORDER BY m.fiOrden, m.fcNombre;
END$$

CREATE PROCEDURE sp_catalogo_unidadmedida_obtener(IN p_fiId INT)
proc: BEGIN
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM unidadmedida WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'La medida no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('unidadmedida', p_fiId) AS fjData;
  SELECT m.fiId, m.fcCodigo, m.fcNombre, m.fiOrden, m.fbActivo, m.fdCreado, m.fiCreadoPor, m.fdModificado, m.fiModificadoPor
  FROM unidadmedida m WHERE m.fiId = p_fiId;
END$$

CREATE PROCEDURE sp_catalogo_unidadmedida_guardar(
  IN p_fiId INT, IN p_fcCodigo VARCHAR(30), IN p_fcNombre VARCHAR(60), IN p_fiOrden INT, IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar la medida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  IF TRIM(IFNULL(p_fcCodigo,'')) = '' THEN SELECT 400 AS fiCodigo, 'El código es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  IF TRIM(IFNULL(p_fcNombre,'')) = '' THEN SELECT 400 AS fiCodigo, 'El nombre es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc; END IF;
  START TRANSACTION;
  IF p_fiId IS NULL OR p_fiId <= 0 THEN
    IF EXISTS (SELECT 1 FROM unidadmedida WHERE fcCodigo = p_fcCodigo) THEN
      ROLLBACK; SELECT 409 AS fiCodigo, 'Ya existe una medida con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    INSERT INTO unidadmedida (fcCodigo, fcNombre, fiOrden, fiCreadoPor, fbActivo)
    VALUES (TRIM(p_fcCodigo), TRIM(p_fcNombre), IFNULL(p_fiOrden,0), p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID(); COMMIT;
    SELECT 201 AS fiCodigo, 'Medida creada correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('unidadmedida', v_id) AS fjData;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM unidadmedida WHERE fiId = p_fiId) THEN
      ROLLBACK; SELECT 404 AS fiCodigo, 'La medida no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM unidadmedida WHERE fcCodigo = p_fcCodigo AND fiId <> p_fiId) THEN
      ROLLBACK; SELECT 409 AS fiCodigo, 'Ya existe una medida con ese código' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    UPDATE unidadmedida SET fcCodigo = TRIM(p_fcCodigo), fcNombre = TRIM(p_fcNombre), fiOrden = IFNULL(p_fiOrden,0),
      fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId WHERE fiId = p_fiId;
    SET v_id = p_fiId; COMMIT;
    SELECT 200 AS fiCodigo, 'Medida guardada correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('unidadmedida', v_id) AS fjData;
  END IF;
END$$

CREATE PROCEDURE sp_catalogo_unidadmedida_activar(IN p_fiId INT, IN p_fbActivo TINYINT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al actualizar la medida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM unidadmedida WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'La medida no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  START TRANSACTION;
  UPDATE unidadmedida SET fbActivo = IF(IFNULL(p_fbActivo,0)=1,1,0), fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId WHERE fiId = p_fiId;
  COMMIT;
  SELECT 200 AS fiCodigo, IF(IFNULL(p_fbActivo,0)=1,'Medida activada correctamente','Medida desactivada correctamente') AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('unidadmedida', p_fiId) AS fjData;
END$$

DELIMITER ;

DROP PROCEDURE IF EXISTS sp_catalogo_combos;
DELIMITER $$
CREATE PROCEDURE sp_catalogo_combos()
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT r.fiId, r.fcCodigo, r.fcNombre FROM region r WHERE r.fbActivo = 1 ORDER BY r.fcNombre;
  SELECT s.fiId, s.fcCodigo, s.fcNombre, s.fcTipo, s.fiRegionId FROM sucursal s WHERE s.fbActivo = 1 ORDER BY s.fcNombre;
  SELECT u.fiId, u.fcCodigo, u.fcNombre, u.fiSucursalId FROM ubicacion u WHERE u.fbActivo = 1 ORDER BY u.fcNombre;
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
  -- Mig 114: tipos de responsable (fcTipo = descripción) y medidas.
  SELECT tr.fiId, tr.fcCodigo, tr.fcNombre, tr.fcDescripcion AS fcTipo, tr.fiOrden FROM tiporesponsable tr WHERE tr.fbActivo = 1 ORDER BY tr.fiOrden, tr.fcNombre;
  SELECT um.fiId, um.fcCodigo, um.fcNombre, um.fiOrden FROM unidadmedida um WHERE um.fbActivo = 1 ORDER BY um.fiOrden, um.fcNombre;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS sp_ticket_asignar;
DELIMITER $$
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
  DECLARE v_asignadoId INT; DECLARE v_histId INT; DECLARE v_antId INT;
  DECLARE v_priResp DATETIME; DECLARE v_limResp DATETIME;
  DECLARE v_nuevaPri DATETIME; DECLARE v_slaResp TINYINT;
  DECLARE v_sapCod VARCHAR(50); DECLARE v_sapNom VARCHAR(200);
  DECLARE v_provLocal INT;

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
  END IF;

  SELECT fiId INTO v_asignadoId FROM estado WHERE fcCodigo = 'ASIGNADO' AND fbActivo = 1 LIMIT 1;

  START TRANSACTION;

  SELECT t.fiEstadoId, e.fcCodigo, t.fdPrimeraRespuesta, t.fdLimiteRespuesta
  INTO v_estadoId, v_estadoCod, v_priResp, v_limResp
  FROM ticket t JOIN estado e ON e.fiId = t.fiEstadoId
  WHERE t.fiId = p_fiTicketId
  FOR UPDATE;

  IF v_estadoCod NOT IN ('APROBADO','ASIGNADO','EN_PROCESO') THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'El ticket no puede asignarse en su estado actual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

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

  IF v_estadoCod = 'APROBADO' THEN
    SET v_antId = v_estadoId;
    INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
    VALUES (p_fiTicketId, v_antId, v_asignadoId, 'Ticket asignado', p_fiUsuarioId, NOW());
    SET v_histId = LAST_INSERT_ID();
  ELSE
    INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
    VALUES (p_fiTicketId, v_estadoId, v_estadoId, 'Responsable actualizado', p_fiUsuarioId, NOW());
    SET v_histId = LAST_INSERT_ID();
  END IF;
  COMMIT;
  SELECT 200 AS fiCodigo, 'Ticket asignado correctamente' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId, 'ticketestado', JSON_ARRAY(v_histId)) AS fjData;
END$$
DELIMITER ;
