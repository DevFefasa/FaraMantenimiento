-- 112_sp_ticket_calendario.sql
-- Reunión 2026-11-16: calendario general con la cantidad de tickets por día (todos los tickets, no solo preventivos).
-- p_fcBase: 'CREADOS' (fdFechaIngreso, por defecto) o 'PROGRAMADOS' (fdFechaProgramada; si no tiene, fecha sugerida).
-- Resultados: cabecera; 1) totales por día; 2) tickets del rango (máx. 2000) para el detalle del día.
-- Callers: ReporteRepositorio.TicketCalendarioAsync (Dashboard/Calendario). Idempotente: DROP + CREATE.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/112_sp_ticket_calendario.sql

SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_ticket_calendario;

DELIMITER $$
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
  INNER JOIN prioridad p ON p.fiId = t.fiPrioridadId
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
DELIMITER ;
