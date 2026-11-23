-- 146_sp_reporte_mensual_etapas.sql
-- Callers: ReporteRepositorio.MensualDetalleAsync (línea ~81-84); ReporteMensualServicio.EnviarInternoAsync;
--          ExportacionServicio.ExcelReporteMensual
-- API: redefine sp_reporte_mensual_detalle (3.er result set: fechas por etapa + cat. contable + costo)
-- Confirm: existe en 135_reporte_mensual_correo.sql; no hay otro SP de etapas. Esta mig lo reemplaza.
-- User: "Punto 21: el reporte mensual... debe adjuntar un Excel con todos los tickets del mes y sus fechas por etapa
--        (creación, evaluación, aprobación, asignación, inicio, resuelto, cierre) y datos clave
--        (sucursal, categoría, prioridad, categoría contable, costo)."
-- Idempotente.

SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_reporte_mensual_detalle;
DELIMITER $$
CREATE PROCEDURE sp_reporte_mensual_detalle(IN p_fdDesde DATETIME, IN p_fdHasta DATETIME)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar el detalle mensual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;

  SELECT t.fiId AS fiTicketId, t.fcNumero, t.fdFechaIngreso, s.fcNombre AS fcSucursalNombre,
         IFNULL(p.fcNombre, 'Sin asignar') AS fcPrioridadNombre,
         e.fcNombre AS fcEstadoNombre,
         TIMESTAMPDIFF(DAY, t.fdFechaIngreso, NOW()) AS fiDiasAbierto,
         t.fcSolicitanteNombre
  FROM ticket t
  INNER JOIN estado e ON e.fiId = t.fiEstadoId AND IFNULL(e.fbFinal, 0) = 0
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  WHERE t.fbActivo = 1
  ORDER BY t.fdFechaIngreso ASC
  LIMIT 25;

  SELECT t.fiId AS fiTicketId, t.fcNumero, t.fdFechaIngreso, s.fcNombre AS fcSucursalNombre,
         IFNULL(p.fcNombre, 'Sin asignar') AS fcPrioridadNombre,
         e.fcNombre AS fcEstadoNombre,
         t.fdLimiteRespuesta, t.fdLimiteSolucion,
         CASE
           WHEN t.fdLimiteSolucion IS NOT NULL AND t.fdLimiteSolucion < NOW()
                AND (t.fbSlaSolucionCumplido IS NULL OR t.fbSlaSolucionCumplido = 0)
             THEN 'SOLUCION'
           WHEN t.fdLimiteRespuesta IS NOT NULL AND t.fdLimiteRespuesta < NOW()
                AND (t.fbSlaRespuestaCumplido IS NULL OR t.fbSlaRespuestaCumplido = 0)
             THEN 'RESPUESTA'
           ELSE 'SLA'
         END AS fcTipoVencimiento,
         t.fcSolicitanteNombre
  FROM ticket t
  INNER JOIN estado e ON e.fiId = t.fiEstadoId AND IFNULL(e.fbFinal, 0) = 0
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  WHERE t.fbActivo = 1
    AND (
      (t.fdLimiteSolucion IS NOT NULL AND t.fdLimiteSolucion < NOW()
        AND (t.fbSlaSolucionCumplido IS NULL OR t.fbSlaSolucionCumplido = 0))
      OR
      (t.fdLimiteRespuesta IS NOT NULL AND t.fdLimiteRespuesta < NOW()
        AND (t.fbSlaRespuestaCumplido IS NULL OR t.fbSlaRespuestaCumplido = 0))
    )
  ORDER BY COALESCE(t.fdLimiteSolucion, t.fdLimiteRespuesta) ASC
  LIMIT 50;

  SELECT t.fiId AS fiTicketId, t.fcNumero,
         t.fdFechaIngreso AS fdCreacion,
         t.fdFechaIngreso,
         (
           SELECT MIN(te.fdFecha)
           FROM ticketestado te
           INNER JOIN estado ee ON ee.fiId = te.fiEstadoId
           WHERE te.fiTicketId = t.fiId AND ee.fcCodigo = 'EN_EVALUACION'
         ) AS fdEvaluacion,
         (
           SELECT MIN(te.fdFecha)
           FROM ticketestado te
           INNER JOIN estado ee ON ee.fiId = te.fiEstadoId
           WHERE te.fiTicketId = t.fiId AND ee.fcCodigo = 'APROBADO'
         ) AS fdAprobacion,
         (
           SELECT MIN(te.fdFecha)
           FROM ticketestado te
           INNER JOIN estado ee ON ee.fiId = te.fiEstadoId
           WHERE te.fiTicketId = t.fiId AND ee.fcCodigo = 'ASIGNADO'
         ) AS fdAsignacion,
         t.fdFechaInicio AS fdInicio,
         t.fdFechaInicio,
         t.fdResuelto,
         t.fdCerrado,
         s.fcNombre AS fcSucursalNombre,
         IFNULL(cat.fcNombre, 'Sin categoría') AS fcCategoriaNombre,
         IFNULL(p.fcNombre, 'Sin asignar') AS fcPrioridadNombre,
         IFNULL(cc.fcNombre, 'Sin categoría contable') AS fcCategoriaContableNombre,
         e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre,
         t.fcSolicitanteNombre,
         CASE WHEN t.fcTipoResponsable = 'PROVEEDOR'
              THEN COALESCE(NULLIF(TRIM(t.fcProveedorSapNombre), ''), pr.fcNombre)
              ELSE tec.fcNombre END AS fcResponsableNombre,
         t.fdFechaSugerida, t.fdFechaProgramada, t.fdPrimeraRespuesta,
         t.fdFechaFin, t.fdValidado,
         t.fdLimiteRespuesta, t.fdLimiteSolucion,
         t.fbSlaRespuestaCumplido, t.fbSlaSolucionCumplido,
         ROUND(IFNULL(pres.fnPres, 0), 2) AS fnCostoPresupuestos,
         ROUND(IFNULL(mat.fnMat, 0), 2) AS fnCostoMateriales,
         ROUND(IFNULL(pres.fnPres, 0) + IFNULL(mat.fnMat, 0), 2) AS fnCostoTotal
  FROM ticket t
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN categoria cat ON cat.fiId = t.fiCategoriaId
  LEFT JOIN categoriacontable cc ON cc.fiId = t.fiCategoriaContableId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  LEFT JOIN tecnico tec ON tec.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
  LEFT JOIN (
    SELECT fiTicketId, SUM(fnMonto) AS fnPres
    FROM ticketpresupuesto
    WHERE fbActivo = 1 AND fcEstado = 'APROBADO'
    GROUP BY fiTicketId
  ) pres ON pres.fiTicketId = t.fiId
  LEFT JOIN (
    SELECT fiTicketId, SUM(fnTotal) AS fnMat
    FROM ticketmaterial
    WHERE fbActivo = 1
    GROUP BY fiTicketId
  ) mat ON mat.fiTicketId = t.fiId
  WHERE t.fbActivo = 1
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
  ORDER BY t.fdFechaIngreso ASC, t.fiId ASC;
END$$
DELIMITER ;
