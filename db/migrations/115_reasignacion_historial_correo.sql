-- 115 (petición 2026-11-17):
--  * sp_ticket_asignar: el historial guarda quién era el responsable y quién quedó ("Responsable: X → Y")
--    y fjData indica si cambió el responsable (cambioResponsable) para avisar por correo al anterior.
--  * sp_correo_ticket_datos: el nombre del responsable usa el proveedor SAP (fcProveedorSapNombre) cuando aplica;
--    antes salía vacío en los correos porque solo leía la tabla proveedor local.
-- Idempotente.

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
  DECLARE v_asignadoId INT; DECLARE v_histId INT;
  DECLARE v_priResp DATETIME; DECLARE v_limResp DATETIME;
  DECLARE v_nuevaPri DATETIME; DECLARE v_slaResp TINYINT;
  DECLARE v_sapCod VARCHAR(50); DECLARE v_sapNom VARCHAR(200);
  DECLARE v_provLocal INT;
  DECLARE v_antNom VARCHAR(200); DECLARE v_nuevoNom VARCHAR(200);
  DECLARE v_coment VARCHAR(500); DECLARE v_cambio TINYINT DEFAULT 0;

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
  SELECT t.fiEstadoId, e.fcCodigo, t.fdPrimeraRespuesta, t.fdLimiteRespuesta,
         CASE WHEN t.fcTipoResponsable = 'PROVEEDOR' THEN COALESCE(NULLIF(t.fcProveedorSapNombre,''), pr.fcNombre)
              WHEN t.fiTecnicoId IS NOT NULL THEN tc.fcNombre END
  INTO v_estadoId, v_estadoCod, v_priResp, v_limResp, v_antNom
  FROM ticket t
  JOIN estado e ON e.fiId = t.fiEstadoId
  LEFT JOIN tecnico tc ON tc.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
  WHERE t.fiId = p_fiTicketId
  FOR UPDATE;

  IF v_estadoCod NOT IN ('APROBADO','ASIGNADO','EN_PROCESO') THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'El ticket no puede asignarse en su estado actual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SET v_cambio = IF(v_antNom IS NOT NULL AND v_antNom <> IFNULL(v_nuevoNom, ''), 1, 0);
  SET v_coment = LEFT(CASE
      WHEN v_antNom IS NULL THEN CONCAT('Ticket asignado a ', IFNULL(v_nuevoNom, '—'))
      WHEN v_cambio = 1 THEN CONCAT('Responsable: ', v_antNom, ' → ', IFNULL(v_nuevoNom, '—'))
      ELSE CONCAT('Responsable sin cambios (', v_antNom, '); se actualizó la programación')
    END, 500);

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
                     'cambioResponsable', JSON_EXTRACT(IF(v_cambio = 1, 'true', 'false'), '$')) AS fjData;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS sp_correo_ticket_datos;
DELIMITER $$
CREATE PROCEDURE sp_correo_ticket_datos(IN p_fiTicketId INT)
proc: BEGIN
  IF NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('ticket', p_fiTicketId) AS fjData;

  SELECT t.fiId, t.fcNumero, t.fdFechaIngreso, t.fcDescripcion, t.fcSolicitanteNombre,
         s.fcNombre AS fcSucursalNombre, p.fcNombre AS fcPrioridadNombre, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre,
         tm.fcNombre AS fcTipoNombre, IFNULL(tm.fbRequiereAprobacion, 1) AS fbRequiereAprobacion,
         c.fcNombre AS fcCategoriaNombre, me.fcNombre AS fcMotivoEsperaNombre,
         t.fcTipoResponsable,
         CASE WHEN t.fcTipoResponsable = 'PROVEEDOR' THEN COALESCE(NULLIF(t.fcProveedorSapNombre,''), pr.fcNombre) ELSE tc.fcNombre END AS fcResponsableNombre,
         t.fdFechaProgramada, t.fdLimiteRespuesta, t.fdLimiteSolucion,
         (SELECT h.fcComentario FROM ticketestado h WHERE h.fiTicketId = t.fiId ORDER BY h.fiId DESC LIMIT 1) AS fcUltimoComentario
  FROM ticket t
  JOIN estado e ON e.fiId = t.fiEstadoId
  JOIN prioridad p ON p.fiId = t.fiPrioridadId
  LEFT JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN tipomantenimiento tm ON tm.fiId = t.fiTipoMantenimientoId
  LEFT JOIN categoria c ON c.fiId = t.fiCategoriaId
  LEFT JOIN motivoespera me ON me.fiId = t.fiMotivoEsperaId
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
