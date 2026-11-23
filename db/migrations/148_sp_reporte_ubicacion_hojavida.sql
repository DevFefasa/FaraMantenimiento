-- 148_sp_reporte_ubicacion_hojavida.sql
-- Callers: ReporteRepositorio.HojaVidaUbicacionAsync (nuevo); ReportesController.HojaVida vista=ubicacion;
--          ExportacionServicio.PdfHojaVidaUbicacion (nuevo)
-- API: sp_reporte_ubicacion_hojavida(p_fiUbicacionId) — cabecera + tickets + totales
-- Schema lectura: ubicacion, ticket.fiUbicacionId, ticketpresupuesto APROBADO, ticketmaterial, DIAS_REINCIDENCIA
-- Confirm: Grep sp_reporte_ubicacion_hojavida = 0 coincidencias; Glob 148*.sql vacío.
-- User instruction: "Punto 22: hoja de vida (Reportes/HojaVida y su PDF): agregar vista por ubicación además de por activo,
--   reincidencias (tickets repetidos en el mismo activo/ubicación dentro de DIAS_REINCIDENCIA) y costo acumulado
--   (presupuestos + materiales)."
-- Idempotente.

SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_reporte_ubicacion_hojavida;
DELIMITER $$
CREATE PROCEDURE sp_reporte_ubicacion_hojavida(IN p_fiUbicacionId INT)
proc: BEGIN
  DECLARE v_dias INT DEFAULT 90;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar la hoja de vida de la ubicación' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF p_fiUbicacionId IS NULL OR p_fiUbicacionId <= 0 THEN
    SELECT 400 AS fiCodigo, 'Seleccione una ubicación' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM ubicacion u WHERE u.fiId = p_fiUbicacionId AND u.fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'La ubicación no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  SELECT CAST(IFNULL(NULLIF(TRIM(fcValor),''),'90') AS UNSIGNED) INTO v_dias
  FROM parametro WHERE fcClave = 'DIAS_REINCIDENCIA' AND fbActivo = 1 LIMIT 1;
  SET v_dias = IFNULL(NULLIF(v_dias, 0), 90);

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ubicacion', p_fiUbicacionId, 'diasReincidencia', v_dias) AS fjData;

  SELECT
    u.fiId AS fiUbicacionId,
    u.fcCodigo,
    u.fcNombre,
    s.fiId AS fiSucursalId,
    s.fcCodigo AS fcSucursalCodigo,
    s.fcNombre AS fcSucursalNombre,
    ed.fcNombre AS fcEdificioNombre,
    (SELECT COUNT(*) FROM activo a WHERE a.fiUbicacionId = u.fiId AND a.fbActivo = 1) AS fiActivos
  FROM ubicacion u
  INNER JOIN sucursal s ON s.fiId = u.fiSucursalId
  LEFT JOIN edificio ed ON ed.fiId = u.fiEdificioId
  WHERE u.fiId = p_fiUbicacionId;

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
    a.fcCodigo AS fcActivoCodigo,
    a.fcNombre AS fcActivoNombre,
    CASE WHEN EXISTS (
      SELECT 1 FROM ticket t2
      WHERE t2.fbActivo = 1
        AND t2.fiUbicacionId = t.fiUbicacionId
        AND t2.fiId <> t.fiId
        AND t2.fdFechaIngreso < t.fdFechaIngreso
        AND t2.fdFechaIngreso >= DATE_SUB(t.fdFechaIngreso, INTERVAL v_dias DAY)
    ) OR IFNULL(t.fbReincidencia, 0) = 1 THEN 1 ELSE 0 END AS fbReincidente,
    ROUND(IFNULL(pres.fnPres, 0), 2) AS fnCostoPresupuestos,
    ROUND(IFNULL(mat.fnMat, 0), 2) AS fnCostoMateriales,
    ROUND(IFNULL(pres.fnPres, 0) + IFNULL(mat.fnMat, 0), 2) AS fnCostoTotal
  FROM ticket t
  INNER JOIN tipomantenimiento tm ON tm.fiId = t.fiTipoMantenimientoId
  LEFT JOIN categoria cat ON cat.fiId = t.fiCategoriaId
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  LEFT JOIN activo a ON a.fiId = t.fiActivoId
  LEFT JOIN (
    SELECT fiTicketId, SUM(fnMonto) AS fnPres
    FROM ticketpresupuesto WHERE fbActivo = 1 AND fcEstado = 'APROBADO' GROUP BY fiTicketId
  ) pres ON pres.fiTicketId = t.fiId
  LEFT JOIN (
    SELECT fiTicketId, SUM(fnTotal) AS fnMat
    FROM ticketmaterial WHERE fbActivo = 1 GROUP BY fiTicketId
  ) mat ON mat.fiTicketId = t.fiId
  WHERE t.fbActivo = 1 AND t.fiUbicacionId = p_fiUbicacionId
  ORDER BY t.fdFechaIngreso DESC;

  SELECT
    COUNT(*) AS fiTickets,
    SUM(CASE WHEN tm.fbEsPreventivo = 0 THEN 1 ELSE 0 END) AS fiCorrectivos,
    SUM(CASE WHEN tm.fbEsPreventivo = 1 THEN 1 ELSE 0 END) AS fiPreventivos,
    SUM(CASE WHEN EXISTS (
      SELECT 1 FROM ticket t2
      WHERE t2.fbActivo = 1 AND t2.fiUbicacionId = t.fiUbicacionId AND t2.fiId <> t.fiId
        AND t2.fdFechaIngreso < t.fdFechaIngreso
        AND t2.fdFechaIngreso >= DATE_SUB(t.fdFechaIngreso, INTERVAL v_dias DAY)
    ) OR IFNULL(t.fbReincidencia, 0) = 1 THEN 1 ELSE 0 END) AS fiReincidencias,
    ROUND(SUM(IFNULL(pres.fnPres, 0)), 2) AS fnCostoPresupuestos,
    ROUND(SUM(IFNULL(mat.fnMat, 0)), 2) AS fnCostoMateriales,
    ROUND(SUM(IFNULL(t.fnCostoManoObra, 0)), 2) AS fnCostoManoObra,
    ROUND(SUM(IFNULL(t.fnCostoProveedor, 0)), 2) AS fnCostoProveedor,
    ROUND(SUM(IFNULL(pres.fnPres, 0) + IFNULL(mat.fnMat, 0)), 2) AS fnCostoTotal,
    ROUND(
      CASE
        WHEN SUM(CASE WHEN tm.fbEsPreventivo = 0 THEN 1 ELSE 0 END) <= 1 THEN NULL
        ELSE TIMESTAMPDIFF(DAY,
          MIN(CASE WHEN tm.fbEsPreventivo = 0 THEN t.fdFechaIngreso END),
          MAX(CASE WHEN tm.fbEsPreventivo = 0 THEN t.fdFechaIngreso END)
        ) / NULLIF(SUM(CASE WHEN tm.fbEsPreventivo = 0 THEN 1 ELSE 0 END) - 1, 0)
      END
    , 2) AS fnMtbfDias,
    MAX(t.fdFechaIngreso) AS fdUltimaIntervencion,
    v_dias AS fiDiasReincidencia
  FROM ticket t
  INNER JOIN tipomantenimiento tm ON tm.fiId = t.fiTipoMantenimientoId
  LEFT JOIN (
    SELECT fiTicketId, SUM(fnMonto) AS fnPres
    FROM ticketpresupuesto WHERE fbActivo = 1 AND fcEstado = 'APROBADO' GROUP BY fiTicketId
  ) pres ON pres.fiTicketId = t.fiId
  LEFT JOIN (
    SELECT fiTicketId, SUM(fnTotal) AS fnMat
    FROM ticketmaterial WHERE fbActivo = 1 GROUP BY fiTicketId
  ) mat ON mat.fiTicketId = t.fiId
  WHERE t.fbActivo = 1 AND t.fiUbicacionId = p_fiUbicacionId;
END$$
DELIMITER ;
