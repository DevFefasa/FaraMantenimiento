-- 135_reporte_mensual_correo.sql
-- Callers: ReporteMensualServicio; SlaTarea (día 1); ReportesController.EnviarMensual
-- API: sp_reporte_mensual_indicadores, sp_reporte_mensual_detalle, sp_reporte_mensual_marcar_enviado
-- Schema: parametro REPORTE_MENSUAL_DESTINATARIOS, REPORTE_MENSUAL_ULTIMO_PERIODO
-- User: "El dia 1 de cada mes se envia automaticamente un correo con el reporte SLA del mes anterior... Excel adjunto... Destinatarios en parametro (REPORTE_MENSUAL_DESTINATARIOS... vacio)"
-- Idempotente. Reutiliza la lógica de sp_reporte_sla / tiempos; no redefine sp_ticket_*.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/135_reporte_mensual_correo.sql

SET NAMES utf8mb4;

INSERT IGNORE INTO parametro (fcClave, fcValor, fcDescripcion, fbActivo)
VALUES
  ('REPORTE_MENSUAL_DESTINATARIOS', '', 'Correos del reporte mensual SLA (separados por coma). Vacío = no envía.', 1),
  ('REPORTE_MENSUAL_ULTIMO_PERIODO', '', 'Periodo yyyy-MM del último reporte mensual enviado (evita reenvío el día 1).', 1);

UPDATE parametro
SET fcDescripcion = 'Correos del reporte mensual SLA (separados por coma). Vacío = no envía.',
    fdModificado = NOW()
WHERE fcClave = 'REPORTE_MENSUAL_DESTINATARIOS';

UPDATE parametro
SET fcDescripcion = 'Periodo yyyy-MM del último reporte mensual enviado (evita reenvío el día 1).',
    fdModificado = NOW()
WHERE fcClave = 'REPORTE_MENSUAL_ULTIMO_PERIODO';

DROP PROCEDURE IF EXISTS sp_reporte_mensual_marcar_enviado;
DELIMITER $$
CREATE PROCEDURE sp_reporte_mensual_marcar_enviado(IN p_fcPeriodo VARCHAR(7))
proc: BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al marcar el envío mensual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  IF TRIM(IFNULL(p_fcPeriodo,'')) = '' OR p_fcPeriodo NOT REGEXP '^[0-9]{4}-[0-9]{2}$' THEN
    SELECT 400 AS fiCodigo, 'El periodo debe ser yyyy-MM' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  UPDATE parametro
  SET fcValor = p_fcPeriodo, fdModificado = NOW()
  WHERE fcClave = 'REPORTE_MENSUAL_ULTIMO_PERIODO' AND fbActivo = 1;

  IF ROW_COUNT() = 0 THEN
    INSERT INTO parametro (fcClave, fcValor, fcDescripcion, fbActivo)
    VALUES ('REPORTE_MENSUAL_ULTIMO_PERIODO', p_fcPeriodo, 'Periodo yyyy-MM del último reporte mensual enviado', 1);
  END IF;

  SELECT 200 AS fiCodigo, 'Periodo de reporte mensual marcado' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('periodo', p_fcPeriodo) AS fjData;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS sp_reporte_mensual_indicadores;
DELIMITER $$
CREATE PROCEDURE sp_reporte_mensual_indicadores(IN p_fdDesde DATETIME, IN p_fdHasta DATETIME)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar el reporte mensual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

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
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  WHERE t.fbActivo = 1
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
  GROUP BY p.fiId, p.fcCodigo, p.fcNombre, p.fiOrden
  ORDER BY p.fiOrden IS NULL, p.fiOrden;

  SELECT
    IFNULL(c.fcCodigo, 'SIN_CATEGORIA') AS fcCategoriaCodigo,
    IFNULL(c.fcNombre, 'Sin categoría') AS fcCategoriaNombre,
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
  LEFT JOIN categoria c ON c.fiId = t.fiCategoriaId
  WHERE t.fbActivo = 1
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
  GROUP BY c.fiId, c.fcCodigo, c.fcNombre
  ORDER BY c.fcNombre IS NULL, c.fcNombre;

  SELECT
    IFNULL(p.fcCodigo, 'SIN_ASIGNAR') AS fcPrioridadCodigo,
    IFNULL(p.fcNombre, 'Sin asignar') AS fcPrioridadNombre,
    COUNT(*) AS fiTickets,
    ROUND(MIN(GREATEST(0, TIMESTAMPDIFF(MINUTE, t.fdFechaIngreso, COALESCE(t.fdCerrado, t.fdResuelto)) - IFNULL(t.fiMinutosEnEspera,0)) / 60.0), 2) AS fnHorasMin,
    ROUND(AVG(GREATEST(0, TIMESTAMPDIFF(MINUTE, t.fdFechaIngreso, COALESCE(t.fdCerrado, t.fdResuelto)) - IFNULL(t.fiMinutosEnEspera,0)) / 60.0), 2) AS fnHorasPromedio,
    ROUND(MAX(GREATEST(0, TIMESTAMPDIFF(MINUTE, t.fdFechaIngreso, COALESCE(t.fdCerrado, t.fdResuelto)) - IFNULL(t.fiMinutosEnEspera,0)) / 60.0), 2) AS fnHorasMax
  FROM ticket t
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  WHERE t.fbActivo = 1
    AND e.fbFinal = 1
    AND COALESCE(t.fdCerrado, t.fdResuelto) IS NOT NULL
    AND (p_fdDesde IS NULL OR COALESCE(t.fdCerrado, t.fdResuelto) >= p_fdDesde)
    AND (p_fdHasta IS NULL OR COALESCE(t.fdCerrado, t.fdResuelto) < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
  GROUP BY p.fiId, p.fcCodigo, p.fcNombre, p.fiOrden
  ORDER BY p.fiOrden IS NULL, p.fiOrden;
END$$
DELIMITER ;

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

  SELECT t.fiId AS fiTicketId, t.fcNumero, t.fdFechaIngreso,
         s.fcNombre AS fcSucursalNombre,
         IFNULL(cat.fcNombre, 'Sin categoría') AS fcCategoriaNombre,
         IFNULL(p.fcNombre, 'Sin asignar') AS fcPrioridadNombre,
         e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre,
         t.fcSolicitanteNombre,
         CASE WHEN t.fcTipoResponsable = 'PROVEEDOR'
              THEN COALESCE(NULLIF(TRIM(t.fcProveedorSapNombre), ''), pr.fcNombre)
              ELSE tec.fcNombre END AS fcResponsableNombre,
         t.fdFechaSugerida, t.fdFechaProgramada, t.fdPrimeraRespuesta,
         t.fdFechaInicio, t.fdFechaFin, t.fdResuelto, t.fdValidado, t.fdCerrado,
         t.fdLimiteRespuesta, t.fdLimiteSolucion,
         t.fbSlaRespuestaCumplido, t.fbSlaSolucionCumplido
  FROM ticket t
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN categoria cat ON cat.fiId = t.fiCategoriaId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  LEFT JOIN tecnico tec ON tec.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
  WHERE t.fbActivo = 1
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
  ORDER BY t.fdFechaIngreso ASC, t.fiId ASC;
END$$
DELIMITER ;
