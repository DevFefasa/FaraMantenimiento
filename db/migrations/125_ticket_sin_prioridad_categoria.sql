-- 125 (2026-11-20): tickets sin prioridad ni categoría (la 122 las dejó NULL al crear; Mantenimiento las establece al evaluar).
-- Cada SP parte de su última versión y solo cambia INNER JOIN → LEFT JOIN a prioridad/categoría del ticket
-- (más textos "Sin asignar" / "Sin categoría" donde se muestran o agrupan):
--  * sp_ticket_obtener (de la 118): LEFT JOIN prioridad y categoría.
--  * sp_ticket_listar (de la 69), sp_ticket_calendario (de la 112): LEFT JOIN.
--  * sp_correo_ticket_datos (de la 115): LEFT JOIN prioridad; fcPrioridadNombre 'Sin asignar'.
--  * sp_reporte_sla / sp_reporte_tiempos (de la 97): grupo "Sin asignar" al final.
--  * sp_reporte_costos / sp_reporte_reincidencia (de la 97), sp_reporte_activo_hojavida (de la 50): "Sin categoría".
--  * sp_ticket_cambiar_prioridad (de la 67): historial "Prioridad establecida: X" cuando no tenía, o "Cambio de prioridad: A → B".
-- Revisados sin cambios: sp_sla_revisar_vencimientos, sp_ticket_cierre_automatico, recordatorio SLA y dashboard usan
-- fdLimite*/fbSla* (NULL hasta establecer prioridad) y no hacen JOIN a prioridad; sp_preventivo_* usan la prioridad del plan.
-- sp_ticket_crear y sp_ticket_listar_vista quedan como los dejó la 122.
-- Idempotente.

SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_ticket_obtener;
DROP PROCEDURE IF EXISTS sp_ticket_listar;
DROP PROCEDURE IF EXISTS sp_ticket_calendario;
DROP PROCEDURE IF EXISTS sp_ticket_cambiar_prioridad;
DROP PROCEDURE IF EXISTS sp_correo_ticket_datos;
DROP PROCEDURE IF EXISTS sp_reporte_sla;
DROP PROCEDURE IF EXISTS sp_reporte_tiempos;
DROP PROCEDURE IF EXISTS sp_reporte_costos;
DROP PROCEDURE IF EXISTS sp_reporte_reincidencia;
DROP PROCEDURE IF EXISTS sp_reporte_activo_hojavida;
DELIMITER $$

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
  LEFT JOIN categoria c ON c.fiId = t.fiCategoriaId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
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

CREATE PROCEDURE sp_ticket_listar(
  IN p_fiSolicitanteId INT,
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
  DECLARE v_offset INT DEFAULT 0;
  DECLARE v_tam INT DEFAULT 20;
  DECLARE v_pag INT DEFAULT 1;
  DECLARE v_total INT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al listar tickets' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SET v_pag = IF(p_fiPagina IS NULL OR p_fiPagina < 1, 1, IF(p_fiPagina > 100000, 100000, p_fiPagina));
  SET v_tam = IF(p_fiTamano IS NULL OR p_fiTamano < 1, 20, IF(p_fiTamano > 200, 200, p_fiTamano));
  SET v_offset = (v_pag - 1) * v_tam;

  SELECT COUNT(*) INTO v_total
  FROM ticket t
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  WHERE t.fbActivo = 1
    AND (p_fiSolicitanteId IS NULL OR p_fiSolicitanteId <= 0 OR t.fiSolicitanteId = p_fiSolicitanteId)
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
         JSON_OBJECT('total', v_total, 'pagina', v_pag, 'tamano', v_tam) AS fjData;

  SELECT t.fiId, t.fcNumero, t.fdFechaIngreso, t.fiSolicitanteId, t.fcSolicitanteNombre,
         t.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         t.fiTipoMantenimientoId, tm.fcNombre AS fcTipoNombre,
         t.fiCategoriaId, c.fcNombre AS fcCategoriaNombre,
         t.fiPrioridadId, p.fcNombre AS fcPrioridadNombre, p.fcCodigo AS fcPrioridadCodigo, p.fcColor AS fcPrioridadColor,
         t.fiEstadoId, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre, e.fcColor AS fcEstadoColor, e.fbFinal,
         t.fcTipoResponsable, t.fiTecnicoId, tec.fcNombre AS fcTecnicoNombre,
         t.fiProveedorId, pr.fcNombre AS fcProveedorNombre,
         t.fbReincidencia, t.fdLimiteRespuesta, t.fdLimiteSolucion,
         t.fbSlaRespuestaCumplido, t.fbSlaSolucionCumplido,
         LEFT(t.fcDescripcion, 160) AS fcDescripcionCorta,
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
  LEFT JOIN categoria c ON c.fiId = t.fiCategoriaId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  LEFT JOIN tecnico tec ON tec.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
  WHERE t.fbActivo = 1
    AND (p_fiSolicitanteId IS NULL OR p_fiSolicitanteId <= 0 OR t.fiSolicitanteId = p_fiSolicitanteId)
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

CREATE PROCEDURE sp_ticket_calendario(
  IN p_fdDesde DATE,
  IN p_fdHasta DATE,
  IN p_fiSucursalId INT,
  IN p_fcBase VARCHAR(20)
)
proc: BEGIN
  DECLARE v_base VARCHAR(20);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar el calendario' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  IF p_fdDesde IS NULL OR p_fdHasta IS NULL OR p_fdHasta < p_fdDesde OR DATEDIFF(p_fdHasta, p_fdDesde) > 62 THEN
    SELECT 400 AS fiCodigo, 'El rango de fechas no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  SET v_base = IF(UPPER(TRIM(IFNULL(p_fcBase, ''))) = 'PROGRAMADOS', 'PROGRAMADOS', 'CREADOS');

  DROP TEMPORARY TABLE IF EXISTS tmp_tk_cal;
  CREATE TEMPORARY TABLE tmp_tk_cal ENGINE=MEMORY AS
  SELECT t.fiId,
         DATE(IF(v_base = 'PROGRAMADOS', COALESCE(t.fdFechaProgramada, t.fdFechaSugerida), t.fdFechaIngreso)) AS fdDia,
         t.fcNumero, LEFT(t.fcDescripcion, 120) AS fcDescripcionCorta,
         s.fcNombre AS fcSucursalNombre,
         e.fcNombre AS fcEstadoNombre, e.fcColor AS fcEstadoColor, e.fbFinal,
         p.fcNombre AS fcPrioridadNombre, p.fcCodigo AS fcPrioridadCodigo,
         tm.fcNombre AS fcTipoNombre
  FROM ticket t
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  INNER JOIN tipomantenimiento tm ON tm.fiId = t.fiTipoMantenimientoId
  WHERE t.fbActivo = 1
    AND (p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR t.fiSucursalId = p_fiSucursalId)
    AND DATE(IF(v_base = 'PROGRAMADOS', COALESCE(t.fdFechaProgramada, t.fdFechaSugerida), t.fdFechaIngreso)) BETWEEN p_fdDesde AND p_fdHasta;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('desde', p_fdDesde, 'hasta', p_fdHasta, 'base', v_base) AS fjData;

  SELECT fdDia,
         COUNT(*) AS fiTotal,
         SUM(CASE WHEN fbFinal = 0 THEN 1 ELSE 0 END) AS fiAbiertos,
         SUM(CASE WHEN fbFinal = 1 THEN 1 ELSE 0 END) AS fiFinalizados,
         SUM(CASE WHEN fcPrioridadCodigo IN ('CRITICA', 'ALTA') THEN 1 ELSE 0 END) AS fiUrgentes
  FROM tmp_tk_cal
  GROUP BY fdDia
  ORDER BY fdDia;

  SELECT fiId, fdDia, fcNumero, fcDescripcionCorta, fcSucursalNombre, fcEstadoNombre, fcEstadoColor, fbFinal,
         fcPrioridadNombre, fcPrioridadCodigo, fcTipoNombre
  FROM tmp_tk_cal
  ORDER BY fdDia, fcNumero
  LIMIT 2000;

  DROP TEMPORARY TABLE IF EXISTS tmp_tk_cal;
END$$

CREATE PROCEDURE sp_ticket_cambiar_prioridad(
  IN p_fiTicketId INT,
  IN p_fiPrioridadId INT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_horasResp INT; DECLARE v_horasSol INT; DECLARE v_ingreso DATETIME; DECLARE v_minEsp INT;
  DECLARE v_estadoId INT; DECLARE v_estadoCod VARCHAR(30); DECLARE v_prioAnt INT; DECLARE v_histId INT;
  DECLARE v_limResp DATETIME; DECLARE v_limSol DATETIME;
  DECLARE v_priResp DATETIME; DECLARE v_resuelto DATETIME;
  DECLARE v_slaResp TINYINT; DECLARE v_slaSol TINYINT;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al cambiar la prioridad' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  IF p_fiTicketId IS NULL OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fiPrioridadId IS NULL OR NOT EXISTS (SELECT 1 FROM prioridad WHERE fiId = p_fiPrioridadId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La prioridad no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT fiHorasRespuesta, fiHorasSolucion INTO v_horasResp, v_horasSol FROM prioridad WHERE fiId = p_fiPrioridadId;

  START TRANSACTION;

  SELECT t.fiEstadoId, e.fcCodigo, t.fiPrioridadId, t.fdFechaIngreso, IFNULL(t.fiMinutosEnEspera,0),
         t.fdPrimeraRespuesta, t.fdResuelto
  INTO v_estadoId, v_estadoCod, v_prioAnt, v_ingreso, v_minEsp, v_priResp, v_resuelto
  FROM ticket t JOIN estado e ON e.fiId = t.fiEstadoId
  WHERE t.fiId = p_fiTicketId
  FOR UPDATE;

  IF v_estadoCod IN ('RESUELTO','VALIDADO','CERRADO','RECHAZADO') OR EXISTS (
    SELECT 1 FROM estado e2 WHERE e2.fiId = v_estadoId AND e2.fbFinal = 1
  ) THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'No se puede cambiar la prioridad en el estado actual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SET v_limResp = DATE_ADD(DATE_ADD(v_ingreso, INTERVAL v_horasResp HOUR), INTERVAL v_minEsp MINUTE);
  SET v_limSol = DATE_ADD(DATE_ADD(v_ingreso, INTERVAL v_horasSol HOUR), INTERVAL v_minEsp MINUTE);

  IF v_priResp IS NOT NULL THEN
    SET v_slaResp = IF(v_priResp <= v_limResp, 1, 0);
  ELSE
    SET v_slaResp = NULL;
  END IF;
  IF v_resuelto IS NOT NULL THEN
    SET v_slaSol = IF(v_resuelto <= v_limSol, 1, 0);
  ELSE
    SET v_slaSol = NULL;
  END IF;

  UPDATE ticket SET
    fiPrioridadId = p_fiPrioridadId,
    fdLimiteRespuesta = v_limResp,
    fdLimiteSolucion = v_limSol,
    fbSlaRespuestaCumplido = IF(v_slaResp IS NOT NULL, v_slaResp, fbSlaRespuestaCumplido),
    fbSlaSolucionCumplido = IF(v_slaSol IS NOT NULL, v_slaSol, fbSlaSolucionCumplido),
    fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
  WHERE fiId = p_fiTicketId;

  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoId, v_estadoId,
          LEFT(IF(v_prioAnt IS NULL,
                 CONCAT('Prioridad establecida: ', (SELECT fcNombre FROM prioridad WHERE fiId = p_fiPrioridadId)),
                 CONCAT('Cambio de prioridad: ', IFNULL((SELECT fcNombre FROM prioridad WHERE fiId = v_prioAnt), '—'), ' → ',
                        (SELECT fcNombre FROM prioridad WHERE fiId = p_fiPrioridadId))), 500),
          p_fiUsuarioId, NOW());
  SET v_histId = LAST_INSERT_ID();
  COMMIT;
  SELECT 200 AS fiCodigo, IF(v_prioAnt IS NULL, 'Prioridad establecida correctamente', 'Prioridad actualizada correctamente') AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId, 'ticketestado', JSON_ARRAY(v_histId)) AS fjData;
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
         c.fcNombre AS fcCategoriaNombre, me.fcNombre AS fcMotivoEsperaNombre,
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

CREATE PROCEDURE sp_reporte_sla(
  IN p_fdDesde DATETIME, IN p_fdHasta DATETIME, IN p_fiSucursalId INT, IN p_fiRegionId INT,
  IN p_fiTipoMantenimientoId INT, IN p_fiCategoriaId INT, IN p_fiPrioridadId INT, IN p_fiEstadoId INT,
  IN p_fiTecnicoId INT, IN p_fiProveedorId INT, IN p_fiAreaId INT, IN p_fiDepartamentoId INT
)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar SLA' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;

  SELECT
    IFNULL(p.fcCodigo, 'SIN_ASIGNAR') AS fcPrioridadCodigo,
    IFNULL(p.fcNombre, 'Sin asignar') AS fcPrioridadNombre,
    COUNT(*) AS fiTickets,
    SUM(CASE WHEN t.fbSlaRespuestaCumplido = 1 THEN 1 ELSE 0 END) AS fiSlaRespuestaOk,
    SUM(CASE WHEN t.fbSlaRespuestaCumplido = 0 THEN 1 ELSE 0 END) AS fiSlaRespuestaNo,
    ROUND(100.0 * SUM(CASE WHEN t.fbSlaRespuestaCumplido = 1 THEN 1 ELSE 0 END)
      / NULLIF(SUM(CASE WHEN t.fbSlaRespuestaCumplido IS NOT NULL THEN 1 ELSE 0 END), 0), 2) AS fnPctSlaRespuesta,
    SUM(CASE WHEN t.fbSlaSolucionCumplido = 1 THEN 1 ELSE 0 END) AS fiSlaSolucionOk,
    SUM(CASE WHEN t.fbSlaSolucionCumplido = 0 THEN 1 ELSE 0 END) AS fiSlaSolucionNo,
    ROUND(100.0 * SUM(CASE WHEN t.fbSlaSolucionCumplido = 1 THEN 1 ELSE 0 END)
      / NULLIF(SUM(CASE WHEN t.fbSlaSolucionCumplido IS NOT NULL THEN 1 ELSE 0 END), 0), 2) AS fnPctSlaSolucion
  FROM ticket t
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  WHERE t.fbActivo = 1
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
    AND (p_fiSucursalId IS NULL OR t.fiSucursalId = p_fiSucursalId)
    AND (p_fiRegionId IS NULL OR s.fiRegionId = p_fiRegionId)
    AND (p_fiTipoMantenimientoId IS NULL OR t.fiTipoMantenimientoId = p_fiTipoMantenimientoId)
    AND (p_fiCategoriaId IS NULL OR t.fiCategoriaId = p_fiCategoriaId)
    AND (p_fiPrioridadId IS NULL OR t.fiPrioridadId = p_fiPrioridadId)
    AND (p_fiEstadoId IS NULL OR t.fiEstadoId = p_fiEstadoId)
    AND (p_fiTecnicoId IS NULL OR t.fiTecnicoId = p_fiTecnicoId)
    AND (p_fiProveedorId IS NULL OR t.fiProveedorId = p_fiProveedorId)
    AND (p_fiAreaId IS NULL OR p_fiAreaId <= 0 OR t.fiAreaId = p_fiAreaId)
    AND (p_fiDepartamentoId IS NULL OR p_fiDepartamentoId <= 0 OR t.fiDepartamentoId = p_fiDepartamentoId)
  GROUP BY p.fiId, p.fcCodigo, p.fcNombre, p.fiOrden
  ORDER BY p.fiOrden IS NULL, p.fiOrden;
END$$

CREATE PROCEDURE sp_reporte_tiempos(
  IN p_fdDesde DATETIME, IN p_fdHasta DATETIME, IN p_fiSucursalId INT, IN p_fiRegionId INT,
  IN p_fiTipoMantenimientoId INT, IN p_fiCategoriaId INT, IN p_fiPrioridadId INT, IN p_fiEstadoId INT,
  IN p_fiTecnicoId INT, IN p_fiProveedorId INT, IN p_fiAreaId INT, IN p_fiDepartamentoId INT
)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar tiempos' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;

  SELECT
    IFNULL(p.fcCodigo, 'SIN_ASIGNAR') AS fcPrioridadCodigo,
    IFNULL(p.fcNombre, 'Sin asignar') AS fcPrioridadNombre,
    COUNT(*) AS fiTickets,
    ROUND(AVG(CASE WHEN t.fdPrimeraRespuesta IS NOT NULL
      THEN TIMESTAMPDIFF(MINUTE, t.fdFechaIngreso, t.fdPrimeraRespuesta) / 60.0 END), 2) AS fnHorasRespuestaPromedio,
    ROUND(AVG(CASE WHEN t.fdResuelto IS NOT NULL
      THEN GREATEST(0, TIMESTAMPDIFF(MINUTE, t.fdFechaIngreso, t.fdResuelto) - IFNULL(t.fiMinutosEnEspera,0)) / 60.0 END), 2) AS fnHorasSolucionPromedio,
    ROUND(AVG(CASE WHEN t.fdResuelto IS NOT NULL
      THEN GREATEST(0, TIMESTAMPDIFF(MINUTE, t.fdFechaIngreso, t.fdResuelto) - IFNULL(t.fiMinutosEnEspera,0)) / 60.0 END), 2) AS fnMttrHoras
  FROM ticket t
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  WHERE t.fbActivo = 1
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
    AND (p_fiSucursalId IS NULL OR t.fiSucursalId = p_fiSucursalId)
    AND (p_fiRegionId IS NULL OR s.fiRegionId = p_fiRegionId)
    AND (p_fiTipoMantenimientoId IS NULL OR t.fiTipoMantenimientoId = p_fiTipoMantenimientoId)
    AND (p_fiCategoriaId IS NULL OR t.fiCategoriaId = p_fiCategoriaId)
    AND (p_fiPrioridadId IS NULL OR t.fiPrioridadId = p_fiPrioridadId)
    AND (p_fiEstadoId IS NULL OR t.fiEstadoId = p_fiEstadoId)
    AND (p_fiTecnicoId IS NULL OR t.fiTecnicoId = p_fiTecnicoId)
    AND (p_fiProveedorId IS NULL OR t.fiProveedorId = p_fiProveedorId)
    AND (p_fiAreaId IS NULL OR p_fiAreaId <= 0 OR t.fiAreaId = p_fiAreaId)
    AND (p_fiDepartamentoId IS NULL OR p_fiDepartamentoId <= 0 OR t.fiDepartamentoId = p_fiDepartamentoId)
  GROUP BY p.fiId, p.fcCodigo, p.fcNombre, p.fiOrden
  ORDER BY p.fiOrden IS NULL, p.fiOrden;
END$$

CREATE PROCEDURE sp_reporte_costos(
  IN p_fdDesde DATETIME, IN p_fdHasta DATETIME, IN p_fiSucursalId INT, IN p_fiRegionId INT,
  IN p_fiTipoMantenimientoId INT, IN p_fiCategoriaId INT, IN p_fiPrioridadId INT, IN p_fiEstadoId INT,
  IN p_fiTecnicoId INT, IN p_fiProveedorId INT, IN p_fiAreaId INT, IN p_fiDepartamentoId INT
)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar costos' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;

  SELECT 'SUCURSAL' AS fcAgrupacion, NULL AS fiActivoId, s.fcCodigo AS fcCodigo, s.fcNombre AS fcNombre,
    COUNT(*) AS fiTickets,
    ROUND(SUM(IFNULL(t.fnCostoManoObra,0)), 2) AS fnCostoManoObra,
    ROUND(SUM(IFNULL(t.fnCostoMateriales,0)), 2) AS fnCostoMateriales,
    ROUND(SUM(IFNULL(t.fnCostoProveedor,0)), 2) AS fnCostoProveedor,
    ROUND(SUM(IFNULL(t.fnCostoManoObra,0)+IFNULL(t.fnCostoMateriales,0)+IFNULL(t.fnCostoProveedor,0)), 2) AS fnCostoTotal
  FROM ticket t
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  WHERE t.fbActivo = 1
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
    AND (p_fiSucursalId IS NULL OR t.fiSucursalId = p_fiSucursalId)
    AND (p_fiRegionId IS NULL OR s.fiRegionId = p_fiRegionId)
    AND (p_fiTipoMantenimientoId IS NULL OR t.fiTipoMantenimientoId = p_fiTipoMantenimientoId)
    AND (p_fiCategoriaId IS NULL OR t.fiCategoriaId = p_fiCategoriaId)
    AND (p_fiPrioridadId IS NULL OR t.fiPrioridadId = p_fiPrioridadId)
    AND (p_fiEstadoId IS NULL OR t.fiEstadoId = p_fiEstadoId)
    AND (p_fiTecnicoId IS NULL OR t.fiTecnicoId = p_fiTecnicoId)
    AND (p_fiProveedorId IS NULL OR t.fiProveedorId = p_fiProveedorId)
    AND (p_fiAreaId IS NULL OR p_fiAreaId <= 0 OR t.fiAreaId = p_fiAreaId)
    AND (p_fiDepartamentoId IS NULL OR p_fiDepartamentoId <= 0 OR t.fiDepartamentoId = p_fiDepartamentoId)
  GROUP BY s.fiId, s.fcCodigo, s.fcNombre
  ORDER BY fnCostoTotal DESC;

  SELECT 'CATEGORIA' AS fcAgrupacion, NULL AS fiActivoId, IFNULL(c.fcCodigo, 'SIN_CATEGORIA') AS fcCodigo, IFNULL(c.fcNombre, 'Sin categoría') AS fcNombre,
    COUNT(*) AS fiTickets,
    ROUND(SUM(IFNULL(t.fnCostoManoObra,0)), 2) AS fnCostoManoObra,
    ROUND(SUM(IFNULL(t.fnCostoMateriales,0)), 2) AS fnCostoMateriales,
    ROUND(SUM(IFNULL(t.fnCostoProveedor,0)), 2) AS fnCostoProveedor,
    ROUND(SUM(IFNULL(t.fnCostoManoObra,0)+IFNULL(t.fnCostoMateriales,0)+IFNULL(t.fnCostoProveedor,0)), 2) AS fnCostoTotal
  FROM ticket t
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN categoria c ON c.fiId = t.fiCategoriaId
  WHERE t.fbActivo = 1
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
    AND (p_fiSucursalId IS NULL OR t.fiSucursalId = p_fiSucursalId)
    AND (p_fiRegionId IS NULL OR s.fiRegionId = p_fiRegionId)
    AND (p_fiTipoMantenimientoId IS NULL OR t.fiTipoMantenimientoId = p_fiTipoMantenimientoId)
    AND (p_fiCategoriaId IS NULL OR t.fiCategoriaId = p_fiCategoriaId)
    AND (p_fiPrioridadId IS NULL OR t.fiPrioridadId = p_fiPrioridadId)
    AND (p_fiEstadoId IS NULL OR t.fiEstadoId = p_fiEstadoId)
    AND (p_fiTecnicoId IS NULL OR t.fiTecnicoId = p_fiTecnicoId)
    AND (p_fiProveedorId IS NULL OR t.fiProveedorId = p_fiProveedorId)
    AND (p_fiAreaId IS NULL OR p_fiAreaId <= 0 OR t.fiAreaId = p_fiAreaId)
    AND (p_fiDepartamentoId IS NULL OR p_fiDepartamentoId <= 0 OR t.fiDepartamentoId = p_fiDepartamentoId)
  GROUP BY c.fiId, c.fcCodigo, c.fcNombre
  ORDER BY fnCostoTotal DESC;

  SELECT 'ACTIVO' AS fcAgrupacion, a.fiId AS fiActivoId, IFNULL(a.fcCodigo,'SIN_ACTIVO') AS fcCodigo, IFNULL(a.fcNombre,'Sin activo') AS fcNombre,
    COUNT(*) AS fiTickets,
    ROUND(SUM(IFNULL(t.fnCostoManoObra,0)), 2) AS fnCostoManoObra,
    ROUND(SUM(IFNULL(t.fnCostoMateriales,0)), 2) AS fnCostoMateriales,
    ROUND(SUM(IFNULL(t.fnCostoProveedor,0)), 2) AS fnCostoProveedor,
    ROUND(SUM(IFNULL(t.fnCostoManoObra,0)+IFNULL(t.fnCostoMateriales,0)+IFNULL(t.fnCostoProveedor,0)), 2) AS fnCostoTotal
  FROM ticket t
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN activo a ON a.fiId = t.fiActivoId
  WHERE t.fbActivo = 1
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
    AND (p_fiSucursalId IS NULL OR t.fiSucursalId = p_fiSucursalId)
    AND (p_fiRegionId IS NULL OR s.fiRegionId = p_fiRegionId)
    AND (p_fiTipoMantenimientoId IS NULL OR t.fiTipoMantenimientoId = p_fiTipoMantenimientoId)
    AND (p_fiCategoriaId IS NULL OR t.fiCategoriaId = p_fiCategoriaId)
    AND (p_fiPrioridadId IS NULL OR t.fiPrioridadId = p_fiPrioridadId)
    AND (p_fiEstadoId IS NULL OR t.fiEstadoId = p_fiEstadoId)
    AND (p_fiTecnicoId IS NULL OR t.fiTecnicoId = p_fiTecnicoId)
    AND (p_fiProveedorId IS NULL OR t.fiProveedorId = p_fiProveedorId)
    AND (p_fiAreaId IS NULL OR p_fiAreaId <= 0 OR t.fiAreaId = p_fiAreaId)
    AND (p_fiDepartamentoId IS NULL OR p_fiDepartamentoId <= 0 OR t.fiDepartamentoId = p_fiDepartamentoId)
  GROUP BY a.fiId, a.fcCodigo, a.fcNombre
  ORDER BY fnCostoTotal DESC
  LIMIT 100;
END$$

CREATE PROCEDURE sp_reporte_reincidencia(
  IN p_fdDesde DATETIME, IN p_fdHasta DATETIME, IN p_fiSucursalId INT, IN p_fiRegionId INT,
  IN p_fiTipoMantenimientoId INT, IN p_fiCategoriaId INT, IN p_fiPrioridadId INT, IN p_fiEstadoId INT,
  IN p_fiTecnicoId INT, IN p_fiProveedorId INT, IN p_fiAreaId INT, IN p_fiDepartamentoId INT
)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar reincidencia' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;

  SELECT
    COUNT(*) AS fiTickets,
    SUM(CASE WHEN t.fbReincidencia = 1 THEN 1 ELSE 0 END) AS fiReincidentes,
    ROUND(100.0 * SUM(CASE WHEN t.fbReincidencia = 1 THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0), 2) AS fnTasaReincidencia
  FROM ticket t
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  WHERE t.fbActivo = 1
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
    AND (p_fiSucursalId IS NULL OR t.fiSucursalId = p_fiSucursalId)
    AND (p_fiRegionId IS NULL OR s.fiRegionId = p_fiRegionId)
    AND (p_fiTipoMantenimientoId IS NULL OR t.fiTipoMantenimientoId = p_fiTipoMantenimientoId)
    AND (p_fiCategoriaId IS NULL OR t.fiCategoriaId = p_fiCategoriaId)
    AND (p_fiPrioridadId IS NULL OR t.fiPrioridadId = p_fiPrioridadId)
    AND (p_fiEstadoId IS NULL OR t.fiEstadoId = p_fiEstadoId)
    AND (p_fiTecnicoId IS NULL OR t.fiTecnicoId = p_fiTecnicoId)
    AND (p_fiProveedorId IS NULL OR t.fiProveedorId = p_fiProveedorId)
    AND (p_fiAreaId IS NULL OR p_fiAreaId <= 0 OR t.fiAreaId = p_fiAreaId)
    AND (p_fiDepartamentoId IS NULL OR p_fiDepartamentoId <= 0 OR t.fiDepartamentoId = p_fiDepartamentoId);

  SELECT
    IFNULL(a.fcCodigo, 'SIN_ACTIVO') AS fcActivoCodigo,
    IFNULL(a.fcNombre, 'Sin activo') AS fcActivoNombre,
    IFNULL(c.fcNombre, 'Sin categoría') AS fcCategoriaNombre,
    s.fcNombre AS fcSucursalNombre,
    COUNT(*) AS fiTickets,
    SUM(CASE WHEN t.fbReincidencia = 1 THEN 1 ELSE 0 END) AS fiReincidentes
  FROM ticket t
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN categoria c ON c.fiId = t.fiCategoriaId
  LEFT JOIN activo a ON a.fiId = t.fiActivoId
  WHERE t.fbActivo = 1
    AND t.fbReincidencia = 1
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
    AND (p_fiSucursalId IS NULL OR t.fiSucursalId = p_fiSucursalId)
    AND (p_fiRegionId IS NULL OR s.fiRegionId = p_fiRegionId)
    AND (p_fiTipoMantenimientoId IS NULL OR t.fiTipoMantenimientoId = p_fiTipoMantenimientoId)
    AND (p_fiCategoriaId IS NULL OR t.fiCategoriaId = p_fiCategoriaId)
    AND (p_fiPrioridadId IS NULL OR t.fiPrioridadId = p_fiPrioridadId)
    AND (p_fiEstadoId IS NULL OR t.fiEstadoId = p_fiEstadoId)
    AND (p_fiTecnicoId IS NULL OR t.fiTecnicoId = p_fiTecnicoId)
    AND (p_fiProveedorId IS NULL OR t.fiProveedorId = p_fiProveedorId)
    AND (p_fiAreaId IS NULL OR p_fiAreaId <= 0 OR t.fiAreaId = p_fiAreaId)
    AND (p_fiDepartamentoId IS NULL OR p_fiDepartamentoId <= 0 OR t.fiDepartamentoId = p_fiDepartamentoId)
  GROUP BY a.fiId, a.fcCodigo, a.fcNombre, c.fcNombre, s.fcNombre
  ORDER BY fiReincidentes DESC
  LIMIT 100;
END$$

CREATE PROCEDURE sp_reporte_activo_hojavida(IN p_fiActivoId INT)
proc: BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar la hoja de vida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF p_fiActivoId IS NULL OR p_fiActivoId <= 0 THEN
    SELECT 400 AS fiCodigo, 'Seleccione un activo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM activo a WHERE a.fiId = p_fiActivoId AND a.fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El activo no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('activo', p_fiActivoId) AS fjData;

  -- 2) Datos del activo
  SELECT
    a.fiId AS fiActivoId,
    a.fcCodigo,
    a.fcNombre,
    a.fcMarca,
    a.fcModelo,
    a.fcSerie,
    a.fdFechaInstalacion,
    s.fcNombre AS fcSucursalNombre,
    s.fcCodigo AS fcSucursalCodigo,
    u.fcNombre AS fcUbicacionNombre,
    c.fcNombre AS fcCategoriaNombre,
    c.fcCodigo AS fcCategoriaCodigo
  FROM activo a
  INNER JOIN sucursal s ON s.fiId = a.fiSucursalId
  LEFT JOIN ubicacion u ON u.fiId = a.fiUbicacionId
  LEFT JOIN categoria c ON c.fiId = a.fiCategoriaId
  WHERE a.fiId = p_fiActivoId;

  -- 3) Tickets del activo
  SELECT
    t.fiId AS fiTicketId,
    t.fcNumero,
    t.fdFechaIngreso,
    tm.fcNombre AS fcTipoNombre,
    tm.fbEsPreventivo,
    IFNULL(cat.fcNombre, 'Sin categoría') AS fcCategoriaNombre,
    e.fcNombre AS fcEstadoNombre,
    e.fcCodigo AS fcEstadoCodigo,
    t.fcDiagnostico,
    t.fcCausaRaiz,
    ROUND(IFNULL(t.fnCostoManoObra,0)+IFNULL(t.fnCostoMateriales,0)+IFNULL(t.fnCostoProveedor,0), 2) AS fnCostoTotal
  FROM ticket t
  INNER JOIN tipomantenimiento tm ON tm.fiId = t.fiTipoMantenimientoId
  LEFT JOIN categoria cat ON cat.fiId = t.fiCategoriaId
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  WHERE t.fbActivo = 1 AND t.fiActivoId = p_fiActivoId
  ORDER BY t.fdFechaIngreso DESC;

  -- 4) Totales
  SELECT
    COUNT(*) AS fiTickets,
    SUM(CASE WHEN tm.fbEsPreventivo = 0 THEN 1 ELSE 0 END) AS fiCorrectivos,
    SUM(CASE WHEN tm.fbEsPreventivo = 1 THEN 1 ELSE 0 END) AS fiPreventivos,
    SUM(CASE WHEN t.fbReincidencia = 1 THEN 1 ELSE 0 END) AS fiReincidencias,
    ROUND(SUM(IFNULL(t.fnCostoManoObra,0)), 2) AS fnCostoManoObra,
    ROUND(SUM(IFNULL(t.fnCostoMateriales,0)), 2) AS fnCostoMateriales,
    ROUND(SUM(IFNULL(t.fnCostoProveedor,0)), 2) AS fnCostoProveedor,
    ROUND(SUM(IFNULL(t.fnCostoManoObra,0)+IFNULL(t.fnCostoMateriales,0)+IFNULL(t.fnCostoProveedor,0)), 2) AS fnCostoTotal,
    ROUND(
      CASE
        WHEN SUM(CASE WHEN tm.fbEsPreventivo = 0 THEN 1 ELSE 0 END) <= 1 THEN NULL
        ELSE TIMESTAMPDIFF(DAY,
          MIN(CASE WHEN tm.fbEsPreventivo = 0 THEN t.fdFechaIngreso END),
          MAX(CASE WHEN tm.fbEsPreventivo = 0 THEN t.fdFechaIngreso END)
        ) / NULLIF(SUM(CASE WHEN tm.fbEsPreventivo = 0 THEN 1 ELSE 0 END) - 1, 0)
      END
    , 2) AS fnMtbfDias,
    MAX(t.fdFechaIngreso) AS fdUltimaIntervencion
  FROM ticket t
  INNER JOIN tipomantenimiento tm ON tm.fiId = t.fiTipoMantenimientoId
  WHERE t.fbActivo = 1 AND t.fiActivoId = p_fiActivoId;
END$$

DELIMITER ;
