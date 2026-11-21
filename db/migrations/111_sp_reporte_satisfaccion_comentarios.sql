-- 111_sp_reporte_satisfaccion_comentarios.sql
-- Reunión 2026-11-16: Gerencia ve las encuestas (calificación y comentarios) en el tablero de satisfacción.
-- Resultados: cabecera estándar; 1) promedio por responsable (técnico o proveedor); 2) encuestas con comentario (todas las respuestas, incluidas las no conformes).
-- Mismos filtros que sp_reporte_satisfaccion. Callers: ReporteRepositorio.SatisfaccionComentariosAsync.
-- Idempotente: DROP + CREATE.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/111_sp_reporte_satisfaccion_comentarios.sql

SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_reporte_satisfaccion_comentarios;

DELIMITER $$
CREATE PROCEDURE sp_reporte_satisfaccion_comentarios(
  IN p_fdDesde DATETIME, IN p_fdHasta DATETIME, IN p_fiSucursalId INT, IN p_fiRegionId INT,
  IN p_fiTipoMantenimientoId INT, IN p_fiCategoriaId INT, IN p_fiPrioridadId INT, IN p_fiEstadoId INT,
  IN p_fiTecnicoId INT, IN p_fiProveedorId INT, IN p_fiAreaId INT, IN p_fiDepartamentoId INT
)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar las encuestas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;

  -- Por responsable: última encuesta de cada ticket.
  SELECT
    CASE WHEN t.fcTipoResponsable = 'PROVEEDOR'
         THEN COALESCE(NULLIF(TRIM(t.fcProveedorSapNombre), ''), pr.fcNombre, 'Proveedor sin nombre')
         ELSE COALESCE(tec.fcNombre, 'Sin responsable') END AS fcResponsable,
    IF(t.fcTipoResponsable = 'PROVEEDOR', 'Proveedor externo', 'Técnico interno') AS fcTipoResponsable,
    COUNT(*) AS fiEncuestas,
    ROUND(AVG(en.fiCalificacion), 2) AS fnCalificacionPromedio,
    ROUND(100.0 * SUM(CASE WHEN en.fbConforme = 1 THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0), 2) AS fnPctConformes
  FROM ticketencuesta en
  INNER JOIN (SELECT fiTicketId, MAX(fiCiclo) AS fiCiclo FROM ticketencuesta GROUP BY fiTicketId) ult
          ON ult.fiTicketId = en.fiTicketId AND ult.fiCiclo = en.fiCiclo
  INNER JOIN ticket t ON t.fiId = en.fiTicketId
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN tecnico tec ON tec.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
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
  GROUP BY 1, 2
  ORDER BY fnCalificacionPromedio DESC, fiEncuestas DESC;

  -- Todas las respuestas (más recientes primero, máx. 500).
  SELECT en.fiTicketId, t.fcNumero, en.fdFecha, en.fiCiclo, en.fiCalificacion, en.fbConforme, en.fcComentario,
         s.fcNombre AS fcSucursalNombre, t.fcSolicitanteNombre,
         CASE WHEN t.fcTipoResponsable = 'PROVEEDOR'
              THEN COALESCE(NULLIF(TRIM(t.fcProveedorSapNombre), ''), pr.fcNombre)
              ELSE tec.fcNombre END AS fcResponsable
  FROM ticketencuesta en
  INNER JOIN ticket t ON t.fiId = en.fiTicketId
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN tecnico tec ON tec.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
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
  ORDER BY en.fdFecha DESC, en.fiId DESC
  LIMIT 500;
END$$
DELIMITER ;
