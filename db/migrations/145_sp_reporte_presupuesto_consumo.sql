-- 145_sp_reporte_presupuesto_consumo.sql
-- Callers: ReporteRepositorio.PresupuestoConsumoAsync (~línea nueva); ReportesController Index pestana=presupuesto;
--          ReporteServicio.PresupuestoConsumoAsync; ExportacionServicio / Views/Reportes/Index
-- API: sp_reporte_presupuesto_consumo(p_fiAnio, p_fiSucursalId, p_fiCategoriaId)
-- Schema lectura: presupuestoanual + ticketpresupuesto(APROBADO) + ticketmaterial; fechas ticket.fdFechaIngreso
-- Confirm: Grep sp_reporte_presupuesto_consumo sin coincidencias; Glob 145*.sql vacío antes de crear.
-- User: "Reporte: consumo mensual (presupuestos aprobados + materiales de tickets) contra lo aprobado, con % usado y semáforo."
-- Idempotente.

SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_reporte_presupuesto_consumo;
DELIMITER $$
CREATE PROCEDURE sp_reporte_presupuesto_consumo(
  IN p_fiAnio INT,
  IN p_fiSucursalId INT,
  IN p_fiCategoriaId INT
)
proc: BEGIN
  DECLARE v_anio INT;
  DECLARE v_ama DECIMAL(8,2) DEFAULT 70;
  DECLARE v_rojo DECIMAL(8,2) DEFAULT 90;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar el consumo de presupuesto' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SET v_anio = IFNULL(NULLIF(p_fiAnio, 0), YEAR(CURDATE()));
  IF v_anio < 2000 OR v_anio > 2100 THEN
    SELECT 400 AS fiCodigo, 'Indique un año válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  SELECT CAST(IFNULL(NULLIF(TRIM(fcValor),''),'70') AS DECIMAL(8,2)) INTO v_ama
  FROM parametro WHERE fcClave = 'PRESUPUESTO_SEMAFORO_AMARILLO' AND fbActivo = 1 LIMIT 1;
  SELECT CAST(IFNULL(NULLIF(TRIM(fcValor),''),'90') AS DECIMAL(8,2)) INTO v_rojo
  FROM parametro WHERE fcClave = 'PRESUPUESTO_SEMAFORO_ROJO' AND fbActivo = 1 LIMIT 1;
  SET v_ama = IFNULL(v_ama, 70);
  SET v_rojo = IFNULL(v_rojo, 90);

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('anio', v_anio) AS fjData;

  SELECT
    pa.fiId AS fiPresupuestoAnualId,
    pa.fiAnio,
    m.fiMes,
    DATE_FORMAT(STR_TO_DATE(CONCAT(pa.fiAnio, '-', LPAD(m.fiMes, 2, '0'), '-01'), '%Y-%m-%d'), '%Y-%m') AS fcPeriodo,
    DATE_FORMAT(STR_TO_DATE(CONCAT(pa.fiAnio, '-', LPAD(m.fiMes, 2, '0'), '-01'), '%Y-%m-%d'), '%b %Y') AS fcPeriodoEtiqueta,
    pa.fiSucursalId,
    s.fcCodigo AS fcSucursalCodigo,
    s.fcNombre AS fcSucursalNombre,
    pa.fiCategoriaId,
    c.fcCodigo AS fcCategoriaCodigo,
    c.fcNombre AS fcCategoriaNombre,
    pa.fnMontoAprobado,
    ROUND(IFNULL(cons.fnConsumoPresupuestos, 0), 2) AS fnConsumoPresupuestos,
    ROUND(IFNULL(cons.fnConsumoMateriales, 0), 2) AS fnConsumoMateriales,
    ROUND(IFNULL(cons.fnConsumoMes, 0), 2) AS fnConsumoMes,
    ROUND(IFNULL(acum.fnConsumoAcumulado, 0), 2) AS fnConsumoAcumulado,
    ROUND(
      CASE WHEN pa.fnMontoAprobado <= 0 THEN NULL
           ELSE 100.0 * IFNULL(acum.fnConsumoAcumulado, 0) / pa.fnMontoAprobado END
    , 2) AS fnPctUsado,
    CASE
      WHEN pa.fnMontoAprobado <= 0 THEN 'GRIS'
      WHEN IFNULL(acum.fnConsumoAcumulado, 0) / pa.fnMontoAprobado * 100 >= v_rojo THEN 'ROJO'
      WHEN IFNULL(acum.fnConsumoAcumulado, 0) / pa.fnMontoAprobado * 100 >= v_ama THEN 'AMARILLO'
      ELSE 'VERDE'
    END AS fcSemaforo
  FROM presupuestoanual pa
  INNER JOIN sucursal s ON s.fiId = pa.fiSucursalId
  INNER JOIN categoria c ON c.fiId = pa.fiCategoriaId
  INNER JOIN (
    SELECT 1 AS fiMes UNION SELECT 2 UNION SELECT 3 UNION SELECT 4 UNION SELECT 5 UNION SELECT 6
    UNION SELECT 7 UNION SELECT 8 UNION SELECT 9 UNION SELECT 10 UNION SELECT 11 UNION SELECT 12
  ) m
  LEFT JOIN (
    SELECT
      t.fiSucursalId,
      t.fiCategoriaId,
      MONTH(t.fdFechaIngreso) AS fiMes,
      SUM(IFNULL(pres.fnPres, 0)) AS fnConsumoPresupuestos,
      SUM(IFNULL(mat.fnMat, 0)) AS fnConsumoMateriales,
      SUM(IFNULL(pres.fnPres, 0) + IFNULL(mat.fnMat, 0)) AS fnConsumoMes
    FROM ticket t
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
      AND YEAR(t.fdFechaIngreso) = v_anio
      AND t.fiCategoriaId IS NOT NULL
    GROUP BY t.fiSucursalId, t.fiCategoriaId, MONTH(t.fdFechaIngreso)
  ) cons ON cons.fiSucursalId = pa.fiSucursalId
       AND cons.fiCategoriaId = pa.fiCategoriaId
       AND cons.fiMes = m.fiMes
  LEFT JOIN (
    SELECT
      x.fiSucursalId,
      x.fiCategoriaId,
      x.fiMes,
      SUM(x.fnConsumoMes) OVER (
        PARTITION BY x.fiSucursalId, x.fiCategoriaId
        ORDER BY x.fiMes
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
      ) AS fnConsumoAcumulado
    FROM (
      SELECT
        t.fiSucursalId,
        t.fiCategoriaId,
        MONTH(t.fdFechaIngreso) AS fiMes,
        SUM(IFNULL(pres.fnPres, 0) + IFNULL(mat.fnMat, 0)) AS fnConsumoMes
      FROM ticket t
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
        AND YEAR(t.fdFechaIngreso) = v_anio
        AND t.fiCategoriaId IS NOT NULL
      GROUP BY t.fiSucursalId, t.fiCategoriaId, MONTH(t.fdFechaIngreso)
    ) x
  ) acum ON acum.fiSucursalId = pa.fiSucursalId
        AND acum.fiCategoriaId = pa.fiCategoriaId
        AND acum.fiMes = m.fiMes
  WHERE pa.fbActivo = 1
    AND pa.fiAnio = v_anio
    AND (p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR pa.fiSucursalId = p_fiSucursalId)
    AND (p_fiCategoriaId IS NULL OR p_fiCategoriaId <= 0 OR pa.fiCategoriaId = p_fiCategoriaId)
    AND (v_anio <> YEAR(CURDATE()) OR m.fiMes <= MONTH(CURDATE()))
  ORDER BY s.fcNombre, c.fcNombre, m.fiMes;
END$$
DELIMITER ;
