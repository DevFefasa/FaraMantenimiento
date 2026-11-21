-- 117 (petición 2026-11-18): presupuesto del proveedor externo con aprobación de jefatura.
--  * ticketpresupuesto: monto, descripción, cotización (adjunto etapa COTIZACION) y decisión de jefatura.
--    Se guarda el proveedor (código/nombre) para saber a qué proveedor corresponde si se reasigna.
--  * Estados del presupuesto (constantes del flujo): PENDIENTE, APROBADO, RECHAZADO.
--  * Regla (en TicketServicio): si el responsable es PROVEEDOR no se puede "Iniciar trabajo" sin un presupuesto
--    APROBADO de ese proveedor.
--  * sp_adjunto_guardar acepta la etapa COTIZACION.
--  * sp_ticket_obtener agrega al final el conjunto de presupuestos del ticket.
-- Idempotente.

CREATE TABLE IF NOT EXISTS ticketpresupuesto (
  fiId INT NOT NULL AUTO_INCREMENT,
  fiTicketId INT NOT NULL,
  fcProveedorCodigo VARCHAR(50) NULL,
  fcProveedorNombre VARCHAR(200) NULL,
  fnMonto DECIMAL(14,2) NOT NULL,
  fcDescripcion VARCHAR(1000) NULL,
  fiAdjuntoId INT NULL,
  fcEstado VARCHAR(20) NOT NULL DEFAULT 'PENDIENTE',
  fcComentarioDecision VARCHAR(500) NULL,
  fiDecididoPor INT NULL,
  fdDecision DATETIME NULL,
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fiCreadoPor INT NULL,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  KEY ix_ticketpresupuesto_ticket (fiTicketId, fbActivo),
  CONSTRAINT fk_ticketpresupuesto_ticket FOREIGN KEY (fiTicketId) REFERENCES ticket (fiId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

DROP PROCEDURE IF EXISTS sp_adjunto_guardar;
DROP PROCEDURE IF EXISTS sp_ticket_presupuesto_guardar;
DROP PROCEDURE IF EXISTS sp_ticket_presupuesto_decidir;
DROP PROCEDURE IF EXISTS sp_ticket_obtener;
DELIMITER $$
CREATE PROCEDURE sp_adjunto_guardar(
  IN p_fcEntidad VARCHAR(50),
  IN p_fiEntidadId INT,
  IN p_fcEtapa VARCHAR(20),
  IN p_fcNombreOriginal VARCHAR(255),
  IN p_fcRuta VARCHAR(500),
  IN p_fcTipoMime VARCHAR(100),
  IN p_fiTamanoBytes BIGINT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE v_etapa VARCHAR(20);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el adjunto' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SET v_etapa = UPPER(TRIM(IFNULL(p_fcEtapa,'')));
  IF TRIM(IFNULL(p_fcEntidad,'')) = '' OR p_fiEntidadId IS NULL OR p_fiEntidadId <= 0 THEN
    SELECT 400 AS fiCodigo, 'La entidad del adjunto es obligatoria' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_etapa NOT IN ('SOLICITUD','ANTES','DESPUES','COTIZACION') THEN
    SELECT 400 AS fiCodigo, 'La etapa debe ser SOLICITUD, ANTES, DESPUES o COTIZACION' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF TRIM(IFNULL(p_fcNombreOriginal,'')) = '' OR TRIM(IFNULL(p_fcRuta,'')) = '' THEN
    SELECT 400 AS fiCodigo, 'El nombre y la ruta del archivo son obligatorios' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  INSERT INTO adjunto (fcEntidad, fiEntidadId, fcEtapa, fcNombreOriginal, fcRuta, fcTipoMime, fiTamanoBytes, fiCreadoPor, fbActivo)
  VALUES (TRIM(p_fcEntidad), p_fiEntidadId, v_etapa, TRIM(p_fcNombreOriginal), TRIM(p_fcRuta),
          NULLIF(TRIM(p_fcTipoMime),''), IFNULL(p_fiTamanoBytes,0), p_fiUsuarioId, 1);
  SET v_id = LAST_INSERT_ID();
  COMMIT;
  SELECT 201 AS fiCodigo, 'Adjunto guardado correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('adjunto', v_id) AS fjData;
END$$

CREATE PROCEDURE sp_ticket_presupuesto_guardar(
  IN p_fiTicketId INT,
  IN p_fnMonto DECIMAL(14,2),
  IN p_fcDescripcion VARCHAR(1000),
  IN p_fiAdjuntoId INT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_estadoId INT; DECLARE v_estadoCod VARCHAR(30); DECLARE v_tipo VARCHAR(20);
  DECLARE v_provCod VARCHAR(50); DECLARE v_provNom VARCHAR(200); DECLARE v_id INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el presupuesto' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SELECT t.fiEstadoId, e.fcCodigo, t.fcTipoResponsable, t.fcProveedorSapCodigo,
         COALESCE(NULLIF(t.fcProveedorSapNombre,''), pr.fcNombre)
    INTO v_estadoId, v_estadoCod, v_tipo, v_provCod, v_provNom
    FROM ticket t JOIN estado e ON e.fiId = t.fiEstadoId
    LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
   WHERE t.fiId = p_fiTicketId AND t.fbActivo = 1;
  IF v_estadoId IS NULL THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF IFNULL(v_tipo,'') <> 'PROVEEDOR' THEN
    SELECT 400 AS fiCodigo, 'El presupuesto aplica solo cuando el responsable es un proveedor externo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_estadoCod NOT IN ('ASIGNADO','EN_PROCESO','EN_ESPERA') THEN
    SELECT 409 AS fiCodigo, 'El ticket no admite presupuesto en su estado actual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fnMonto IS NULL OR p_fnMonto <= 0 THEN
    SELECT 400 AS fiCodigo, 'Escriba el monto del presupuesto' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fiAdjuntoId IS NULL OR NOT EXISTS (SELECT 1 FROM adjunto WHERE fiId = p_fiAdjuntoId AND fcEntidad = 'TICKET'
        AND fiEntidadId = p_fiTicketId AND fcEtapa = 'COTIZACION' AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'Adjunte la cotización del proveedor' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF EXISTS (SELECT 1 FROM ticketpresupuesto WHERE fiTicketId = p_fiTicketId AND fbActivo = 1 AND fcEstado = 'PENDIENTE') THEN
    SELECT 409 AS fiCodigo, 'Ya hay un presupuesto pendiente de aprobación' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  INSERT INTO ticketpresupuesto (fiTicketId, fcProveedorCodigo, fcProveedorNombre, fnMonto, fcDescripcion, fiAdjuntoId, fcEstado, fiCreadoPor)
  VALUES (p_fiTicketId, v_provCod, v_provNom, ROUND(p_fnMonto,2), NULLIF(TRIM(p_fcDescripcion),''), p_fiAdjuntoId, 'PENDIENTE', p_fiUsuarioId);
  SET v_id = LAST_INSERT_ID();
  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoId, v_estadoId,
          LEFT(CONCAT('Presupuesto enviado a jefatura: L ', FORMAT(p_fnMonto, 2), ' (', IFNULL(v_provNom,'proveedor'), ')'), 500),
          p_fiUsuarioId, NOW());
  COMMIT;
  SELECT 200 AS fiCodigo, 'Presupuesto enviado a jefatura para su aprobación' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId, 'presupuesto', v_id) AS fjData;
END$$

CREATE PROCEDURE sp_ticket_presupuesto_decidir(
  IN p_fiPresupuestoId INT,
  IN p_fiTicketId INT,
  IN p_fbAprobar TINYINT,
  IN p_fcComentario VARCHAR(500),
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_estado VARCHAR(20); DECLARE v_monto DECIMAL(14,2); DECLARE v_estadoTicket INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al registrar la decisión' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  START TRANSACTION;
  SELECT p.fcEstado, p.fnMonto, t.fiEstadoId INTO v_estado, v_monto, v_estadoTicket
    FROM ticketpresupuesto p JOIN ticket t ON t.fiId = p.fiTicketId
   WHERE p.fiId = p_fiPresupuestoId AND p.fiTicketId = p_fiTicketId AND p.fbActivo = 1
   FOR UPDATE;
  IF v_estado IS NULL THEN
    ROLLBACK; SELECT 404 AS fiCodigo, 'El presupuesto no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_estado <> 'PENDIENTE' THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'El presupuesto ya fue revisado' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF IFNULL(p_fbAprobar,0) = 0 AND TRIM(IFNULL(p_fcComentario,'')) = '' THEN
    ROLLBACK; SELECT 400 AS fiCodigo, 'Escriba el motivo del rechazo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  UPDATE ticketpresupuesto SET
    fcEstado = IF(IFNULL(p_fbAprobar,0) = 1, 'APROBADO', 'RECHAZADO'),
    fcComentarioDecision = NULLIF(TRIM(p_fcComentario),''),
    fiDecididoPor = p_fiUsuarioId, fdDecision = NOW()
  WHERE fiId = p_fiPresupuestoId;
  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoTicket, v_estadoTicket,
          LEFT(CONCAT(IF(IFNULL(p_fbAprobar,0) = 1, 'Presupuesto aprobado: L ', 'Presupuesto rechazado: L '), FORMAT(v_monto, 2),
                      IF(TRIM(IFNULL(p_fcComentario,'')) = '', '', CONCAT('. ', TRIM(p_fcComentario)))), 500),
          p_fiUsuarioId, NOW());
  COMMIT;
  SELECT 200 AS fiCodigo, IF(IFNULL(p_fbAprobar,0) = 1, 'Presupuesto aprobado', 'Presupuesto rechazado') AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId, 'presupuesto', p_fiPresupuestoId) AS fjData;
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
           WHEN t.fdLimiteSolucion IS NOT NULL AND TIMESTAMPDIFF(SECOND, t.fdFechaIngreso, NOW()) >=
                0.75 * TIMESTAMPDIFF(SECOND, t.fdFechaIngreso, t.fdLimiteSolucion) THEN 'AMARILLO'
           ELSE 'VERDE'
         END AS fcSemaforoSla
  FROM ticket t
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  INNER JOIN tipomantenimiento tm ON tm.fiId = t.fiTipoMantenimientoId
  INNER JOIN categoria c ON c.fiId = t.fiCategoriaId
  INNER JOIN prioridad p ON p.fiId = t.fiPrioridadId
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  LEFT JOIN area ar ON ar.fiId = t.fiAreaId
  LEFT JOIN departamento dp ON dp.fiId = t.fiDepartamentoId
  LEFT JOIN ubicacion u ON u.fiId = t.fiUbicacionId
  LEFT JOIN activo a ON a.fiId = t.fiActivoId
  LEFT JOIN motivoespera me ON me.fiId = t.fiMotivoEsperaId
  LEFT JOIN tecnico tec ON tec.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
  LEFT JOIN ticket tr ON tr.fiId = t.fiTicketReincidenteId
  WHERE t.fiId = p_fiTicketId;

  SELECT te.fiId, te.fiTicketId, te.fiEstadoAnteriorId, ea.fcCodigo AS fcEstadoAnteriorCodigo, ea.fcNombre AS fcEstadoAnteriorNombre,
         te.fiEstadoId, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre, e.fcColor AS fcEstadoColor,
         te.fiMotivoEsperaId, me.fcNombre AS fcMotivoEsperaNombre, te.fcComentario, te.fiUsuarioId,
         us.fcNombre AS fcUsuarioNombre, te.fdFecha
  FROM ticketestado te
  INNER JOIN estado e ON e.fiId = te.fiEstadoId
  LEFT JOIN estado ea ON ea.fiId = te.fiEstadoAnteriorId
  LEFT JOIN motivoespera me ON me.fiId = te.fiMotivoEsperaId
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

  -- Presupuestos del proveedor externo (mig 117).
  SELECT p.fiId, p.fiTicketId, p.fcProveedorCodigo, p.fcProveedorNombre, p.fnMonto, p.fcDescripcion, p.fiAdjuntoId,
         a.fcNombreOriginal AS fcAdjuntoNombre, p.fcEstado, p.fcComentarioDecision, p.fdDecision,
         ud.fcNombre AS fcDecididoPorNombre, p.fdCreado, uc.fcNombre AS fcCreadoPorNombre
  FROM ticketpresupuesto p
  LEFT JOIN adjunto a ON a.fiId = p.fiAdjuntoId
  LEFT JOIN usuario ud ON ud.fiId = p.fiDecididoPor
  LEFT JOIN usuario uc ON uc.fiId = p.fiCreadoPor
  WHERE p.fiTicketId = p_fiTicketId AND p.fbActivo = 1
  ORDER BY p.fiId DESC;
END$$
DELIMITER ;
