-- 134 (petición 2026-11-21): costos por categoría contable (OPEX / CAPEX sostenimiento / CAPEX crecimiento, mig 133)
-- en Reportes → Costos y en su exportación. Mismos filtros que sp_reporte_costos; los tickets sin categoría contable
-- salen como "Sin clasificar".
-- Idempotente.

SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_reporte_costos_contable;
DELIMITER $$
CREATE PROCEDURE sp_reporte_costos_contable(
  IN p_fdDesde DATETIME, IN p_fdHasta DATETIME, IN p_fiSucursalId INT, IN p_fiRegionId INT,
  IN p_fiTipoMantenimientoId INT, IN p_fiCategoriaId INT, IN p_fiPrioridadId INT, IN p_fiEstadoId INT,
  IN p_fiTecnicoId INT, IN p_fiProveedorId INT, IN p_fiAreaId INT, IN p_fiDepartamentoId INT
)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar los costos por categoría contable' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;

  SELECT 'CATEGORIA_CONTABLE' AS fcAgrupacion, NULL AS fiActivoId,
    IFNULL(cc.fcCodigo, 'SIN_CLASIFICAR') AS fcCodigo, IFNULL(cc.fcNombre, 'Sin clasificar') AS fcNombre,
    COUNT(*) AS fiTickets,
    ROUND(SUM(IFNULL(t.fnCostoManoObra,0)), 2) AS fnCostoManoObra,
    ROUND(SUM(IFNULL(t.fnCostoMateriales,0)), 2) AS fnCostoMateriales,
    ROUND(SUM(IFNULL(t.fnCostoProveedor,0)), 2) AS fnCostoProveedor,
    ROUND(SUM(IFNULL(t.fnCostoManoObra,0)+IFNULL(t.fnCostoMateriales,0)+IFNULL(t.fnCostoProveedor,0)), 2) AS fnCostoTotal
  FROM ticket t
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN categoriacontable cc ON cc.fiId = t.fiCategoriaContableId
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
  GROUP BY cc.fiId, cc.fcCodigo, cc.fcNombre, cc.fiOrden
  ORDER BY cc.fiId IS NULL, cc.fiOrden, fnCostoTotal DESC;
END$$
DELIMITER ;
