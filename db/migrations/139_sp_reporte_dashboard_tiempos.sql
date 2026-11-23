-- Etapa 2, punto 20: datos del Dashboard de tiempos.
-- Result sets: 1) respuesta estándar, 2) cerrados, 3) abiertos, 4) promedio por etapa.
-- Cerrados: estado CERRADO con fdCerrado dentro del rango de fechas.
-- Abiertos: foto actual (estado no final); NO se filtran por fecha para no ocultar los más antiguos.
-- Etapas: tickets ingresados en el rango. Solo tramos terminados; las filas del historial
-- sin cambio de estado (comentarios, presupuestos) no parten la etapa, y los reingresos se acumulan.
-- Tiempos en horas corridas, incluyen el tiempo en espera.
SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_reporte_dashboard_tiempos;
DELIMITER $$
CREATE PROCEDURE sp_reporte_dashboard_tiempos(
  IN p_fdDesde DATETIME,
  IN p_fdHasta DATETIME,
  IN p_fiSucursalId INT,
  IN p_fiCategoriaId INT,
  IN p_fiPrioridadId INT,
  IN p_fiUsuarioId INT,
  IN p_fbVerTodos TINYINT(1)
)
proc: BEGIN
  DECLARE v_verTodos TINYINT(1) DEFAULT IFNULL(p_fbVerTodos, 0);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar los tiempos' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF v_verTodos = 0 AND IFNULL(p_fiUsuarioId, 0) <= 0 THEN
    SELECT 403 AS fiCodigo, 'No tiene permiso para consultar estos datos' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;

  -- Cerrados
  SELECT
    t.fiId AS fiTicketId,
    t.fcNumero,
    t.fiCategoriaId,
    IFNULL(c.fcNombre, 'Sin categoría') AS fcCategoriaNombre,
    c.fiOrden AS fiCategoriaOrden,
    t.fiPrioridadId,
    IFNULL(p.fcNombre, 'Sin prioridad') AS fcPrioridadNombre,
    p.fiOrden AS fiPrioridadOrden,
    p.fcColor AS fcPrioridadColor,
    CASE WHEN t.fdResuelto IS NOT NULL
      THEN GREATEST(0, TIMESTAMPDIFF(SECOND, t.fdFechaIngreso, t.fdResuelto)) / 3600.0 END AS fnHorasResolucion,
    GREATEST(0, TIMESTAMPDIFF(SECOND, t.fdFechaIngreso, t.fdCerrado)) / 3600.0 AS fnHorasCierre
  FROM ticket t
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  LEFT JOIN categoria c ON c.fiId = t.fiCategoriaId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  WHERE t.fbActivo = 1
    AND e.fcCodigo = 'CERRADO'
    AND t.fdCerrado IS NOT NULL
    AND (p_fdDesde IS NULL OR t.fdCerrado >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdCerrado < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
    AND (p_fiSucursalId IS NULL OR t.fiSucursalId = p_fiSucursalId)
    AND (p_fiCategoriaId IS NULL OR t.fiCategoriaId = p_fiCategoriaId)
    AND (p_fiPrioridadId IS NULL OR t.fiPrioridadId = p_fiPrioridadId)
    AND (v_verTodos = 1 OR t.fiSolicitanteId = p_fiUsuarioId);

  -- Abiertos (sin filtro de fecha)
  SELECT
    t.fiId AS fiTicketId,
    t.fcNumero,
    t.fdFechaIngreso,
    t.fiEstadoId,
    e.fcNombre AS fcEstadoNombre,
    e.fiOrden AS fiEstadoOrden,
    e.fcColor AS fcEstadoColor,
    t.fiCategoriaId,
    IFNULL(c.fcNombre, 'Sin categoría') AS fcCategoriaNombre,
    c.fiOrden AS fiCategoriaOrden,
    t.fiPrioridadId,
    IFNULL(p.fcNombre, 'Sin prioridad') AS fcPrioridadNombre,
    p.fiOrden AS fiPrioridadOrden,
    p.fcColor AS fcPrioridadColor,
    GREATEST(0, TIMESTAMPDIFF(SECOND, t.fdFechaIngreso, NOW())) / 3600.0 AS fnHorasAbierto
  FROM ticket t
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  LEFT JOIN categoria c ON c.fiId = t.fiCategoriaId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  WHERE t.fbActivo = 1
    AND e.fbFinal = 0
    AND (p_fiSucursalId IS NULL OR t.fiSucursalId = p_fiSucursalId)
    AND (p_fiCategoriaId IS NULL OR t.fiCategoriaId = p_fiCategoriaId)
    AND (p_fiPrioridadId IS NULL OR t.fiPrioridadId = p_fiPrioridadId)
    AND (v_verTodos = 1 OR t.fiSolicitanteId = p_fiUsuarioId)
  ORDER BY t.fdFechaIngreso, t.fiId;

  -- Promedio por etapa (tiempo acumulado por ticket, promediado entre los que pasaron por ella)
  WITH cambios AS (
    SELECT
      h.fiTicketId,
      es.fcCodigo,
      h.fdFecha,
      LEAD(h.fdFecha) OVER (PARTITION BY h.fiTicketId ORDER BY h.fdFecha, h.fiId) AS fdSiguiente
    FROM ticketestado h
    INNER JOIN ticket t ON t.fiId = h.fiTicketId
    INNER JOIN estado es ON es.fiId = h.fiEstadoId
    WHERE t.fbActivo = 1
      AND (h.fiEstadoAnteriorId IS NULL OR h.fiEstadoAnteriorId <> h.fiEstadoId)
      AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
      AND (p_fdHasta IS NULL OR t.fdFechaIngreso < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
      AND (p_fiSucursalId IS NULL OR t.fiSucursalId = p_fiSucursalId)
      AND (p_fiCategoriaId IS NULL OR t.fiCategoriaId = p_fiCategoriaId)
      AND (p_fiPrioridadId IS NULL OR t.fiPrioridadId = p_fiPrioridadId)
      AND (v_verTodos = 1 OR t.fiSolicitanteId = p_fiUsuarioId)
  ),
  por_ticket AS (
    SELECT
      fiTicketId,
      CASE fcCodigo
        WHEN 'RECIBIDO' THEN 1
        WHEN 'EN_EVALUACION' THEN 2
        WHEN 'APROBADO' THEN 3
        WHEN 'ASIGNADO' THEN 3
        WHEN 'EN_PROCESO' THEN 4
        WHEN 'EN_ESPERA' THEN 5
        WHEN 'RESUELTO' THEN 6
      END AS fiEtapa,
      SUM(TIMESTAMPDIFF(SECOND, fdFecha, fdSiguiente)) AS fiSegundos
    FROM cambios
    WHERE fdSiguiente IS NOT NULL
    GROUP BY fiTicketId, fiEtapa
  ),
  etapas AS (
    SELECT 1 AS fiOrden, 'Recibido' AS fcEtapa
    UNION ALL SELECT 2, 'Evaluación'
    UNION ALL SELECT 3, 'Aprobado / Asignado'
    UNION ALL SELECT 4, 'En proceso'
    UNION ALL SELECT 5, 'En espera'
    UNION ALL SELECT 6, 'Resuelto'
  )
  SELECT
    et.fiOrden,
    et.fcEtapa,
    COUNT(pt.fiTicketId) AS fiTickets,
    MIN(pt.fiSegundos) / 3600.0 AS fnHorasMinimo,
    AVG(pt.fiSegundos) / 3600.0 AS fnHorasPromedio,
    MAX(pt.fiSegundos) / 3600.0 AS fnHorasMaximo
  FROM etapas et
  LEFT JOIN por_ticket pt ON pt.fiEtapa = et.fiOrden
  GROUP BY et.fiOrden, et.fcEtapa
  ORDER BY et.fiOrden;
END$$
DELIMITER ;
