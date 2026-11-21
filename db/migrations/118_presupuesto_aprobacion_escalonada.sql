-- 118 (reunión 2026-11-20): aprobación escalonada del presupuesto del proveedor externo.
--  * presupuestonivel: niveles de aprobación (1 encargado, 2 jefatura, 3 gerencia...). Quién aprueba cada nivel
--    se configura por rol (fiRolId) o por usuario (fiUsuarioId); un nivel sin rol ni usuario se salta.
--    El límite de cada nivel sale de parametro (fcClaveMonto); valor vacío = sin límite definido.
--    El último nivel configurado no tiene límite ni botón Escalar.
--  * parametro: APROBACION_MONTO_NIVEL1 / APROBACION_MONTO_NIVEL2 (vacíos: montos por confirmar).
--  * ticketpresupuesto.fiNivelActual: nivel que debe decidir el presupuesto pendiente.
--  * ticketpresupuestopaso: historial (quién, cuándo, nivel, monto, acción, comentario).
--  * Acciones: ENVIADO, APROBADO, RECHAZADO, ESCALADO. Comentario obligatorio al rechazar o escalar.
--  * sp_ticket_presupuesto_decidir cambia p_fbAprobar por p_fcAccion (APROBAR/RECHAZAR/ESCALAR).
--  * sp_ticket_obtener (parte de la versión de la 117) agrega pasos y niveles al final.
-- Idempotente.

SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS presupuestonivel (
  fiId INT NOT NULL AUTO_INCREMENT,
  fiNivel INT NOT NULL,
  fcNombre VARCHAR(100) NOT NULL,
  fiRolId INT NULL,
  fiUsuarioId INT NULL,
  fcClaveMonto VARCHAR(50) NULL COMMENT 'Clave en parametro con el monto máximo que aprueba este nivel',
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fiCreadoPor INT NULL,
  fdModificado DATETIME NULL,
  fiModificadoPor INT NULL,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_presupuestonivel_nivel (fiNivel),
  KEY ix_presupuestonivel_rol (fiRolId),
  KEY ix_presupuestonivel_usuario (fiUsuarioId),
  CONSTRAINT fk_presupuestonivel_rol FOREIGN KEY (fiRolId) REFERENCES rol (fiId),
  CONSTRAINT fk_presupuestonivel_usuario FOREIGN KEY (fiUsuarioId) REFERENCES usuario (fiId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Nivel 1 (encargado que contrata externos) queda sin asignar: configure fiUsuarioId o fiRolId.
-- Mientras no se configure, el presupuesto empieza en jefatura (como en la 117).
INSERT IGNORE INTO presupuestonivel (fiNivel, fcNombre, fiRolId, fiUsuarioId, fcClaveMonto) VALUES
  (1, 'Encargado', NULL, NULL, 'APROBACION_MONTO_NIVEL1'),
  (2, 'Jefatura', (SELECT fiId FROM rol WHERE fcCodigo = 'JEFATURA'), NULL, 'APROBACION_MONTO_NIVEL2'),
  (3, 'Gerencia', (SELECT fiId FROM rol WHERE fcCodigo = 'GERENCIA'), NULL, NULL);

INSERT IGNORE INTO parametro (fcClave, fcValor, fcDescripcion, fbActivo) VALUES
  ('APROBACION_MONTO_NIVEL1', '', 'Monto máximo (L) que aprueba el nivel 1 de presupuestos (encargado). Vacío = sin límite definido', 1),
  ('APROBACION_MONTO_NIVEL2', '', 'Monto máximo (L) que aprueba el nivel 2 de presupuestos (jefatura). Vacío = sin límite definido', 1);

ALTER TABLE ticketpresupuesto ADD COLUMN IF NOT EXISTS fiNivelActual INT NULL COMMENT 'Nivel que debe decidir (presupuestonivel.fiNivel)' AFTER fcEstado;

CREATE TABLE IF NOT EXISTS ticketpresupuestopaso (
  fiId INT NOT NULL AUTO_INCREMENT,
  fiPresupuestoId INT NOT NULL,
  fiTicketId INT NOT NULL,
  fiNivel INT NULL,
  fcNivelNombre VARCHAR(100) NULL,
  fnMonto DECIMAL(14,2) NOT NULL,
  fcAccion VARCHAR(20) NOT NULL,
  fcComentario VARCHAR(500) NULL,
  fiUsuarioId INT NULL,
  fdFecha DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (fiId),
  KEY ix_ticketpresupuestopaso_ticket (fiTicketId),
  KEY ix_ticketpresupuestopaso_presupuesto (fiPresupuestoId),
  CONSTRAINT fk_ticketpresupuestopaso_presupuesto FOREIGN KEY (fiPresupuestoId) REFERENCES ticketpresupuesto (fiId),
  CONSTRAINT fk_ticketpresupuestopaso_ticket FOREIGN KEY (fiTicketId) REFERENCES ticket (fiId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

DROP FUNCTION IF EXISTS fn_presupuesto_nivel_limite;
DROP FUNCTION IF EXISTS fn_presupuesto_nivel_siguiente;
DROP FUNCTION IF EXISTS fn_presupuesto_es_aprobador;
DROP PROCEDURE IF EXISTS sp_ticket_presupuesto_guardar;
DROP PROCEDURE IF EXISTS sp_ticket_presupuesto_decidir;
DROP PROCEDURE IF EXISTS sp_ticket_presupuesto_aprobadores_listar;
DROP PROCEDURE IF EXISTS sp_ticket_obtener;
DELIMITER $$

-- Siguiente nivel configurado (activo y con rol o usuario) después de p_fiNivel; NULL si no hay.
-- Con p_fiNivel = 0 devuelve el primer nivel.
CREATE FUNCTION fn_presupuesto_nivel_siguiente(p_fiNivel INT) RETURNS INT
READS SQL DATA
BEGIN
  RETURN (SELECT MIN(fiNivel) FROM presupuestonivel
           WHERE fbActivo = 1 AND fiNivel > IFNULL(p_fiNivel, 0)
             AND (fiRolId IS NOT NULL OR fiUsuarioId IS NOT NULL));
END$$

-- Monto máximo que aprueba el nivel. NULL = sin límite (último nivel, sin clave o valor vacío/no numérico).
CREATE FUNCTION fn_presupuesto_nivel_limite(p_fiNivel INT) RETURNS DECIMAL(14,2)
READS SQL DATA
BEGIN
  DECLARE v_valor VARCHAR(250);
  IF fn_presupuesto_nivel_siguiente(p_fiNivel) IS NULL THEN RETURN NULL; END IF;
  SELECT REPLACE(TRIM(pa.fcValor), ',', '') INTO v_valor
    FROM presupuestonivel n JOIN parametro pa ON pa.fcClave = n.fcClaveMonto AND pa.fbActivo = 1
   WHERE n.fiNivel = p_fiNivel LIMIT 1;
  IF v_valor IS NULL OR v_valor NOT REGEXP '^[0-9]+(\\.[0-9]{1,2})?$' THEN RETURN NULL; END IF;
  RETURN CAST(v_valor AS DECIMAL(14,2));
END$$

-- 1 si el usuario aprueba en ese nivel (por usuario asignado o por su rol).
CREATE FUNCTION fn_presupuesto_es_aprobador(p_fiNivel INT, p_fiUsuarioId INT) RETURNS TINYINT
READS SQL DATA
BEGIN
  RETURN EXISTS (SELECT 1 FROM presupuestonivel n JOIN usuario u ON u.fiId = p_fiUsuarioId AND u.fbActivo = 1
                  WHERE n.fiNivel = p_fiNivel AND n.fbActivo = 1
                    AND (n.fiUsuarioId = u.fiId OR (n.fiRolId IS NOT NULL AND n.fiRolId = u.fiRolId)));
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
  DECLARE v_nivel INT; DECLARE v_nivelNom VARCHAR(100);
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
  SET v_nivel = fn_presupuesto_nivel_siguiente(0);
  IF v_nivel IS NULL THEN
    SELECT 409 AS fiCodigo, 'No hay niveles de aprobación de presupuestos configurados' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT fcNombre INTO v_nivelNom FROM presupuestonivel WHERE fiNivel = v_nivel;

  START TRANSACTION;
  INSERT INTO ticketpresupuesto (fiTicketId, fcProveedorCodigo, fcProveedorNombre, fnMonto, fcDescripcion, fiAdjuntoId, fcEstado, fiNivelActual, fiCreadoPor)
  VALUES (p_fiTicketId, v_provCod, v_provNom, ROUND(p_fnMonto,2), NULLIF(TRIM(p_fcDescripcion),''), p_fiAdjuntoId, 'PENDIENTE', v_nivel, p_fiUsuarioId);
  SET v_id = LAST_INSERT_ID();
  INSERT INTO ticketpresupuestopaso (fiPresupuestoId, fiTicketId, fiNivel, fcNivelNombre, fnMonto, fcAccion, fcComentario, fiUsuarioId, fdFecha)
  VALUES (v_id, p_fiTicketId, v_nivel, v_nivelNom, ROUND(p_fnMonto,2), 'ENVIADO', NULLIF(TRIM(p_fcDescripcion),''), p_fiUsuarioId, NOW());
  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoId, v_estadoId,
          LEFT(CONCAT('Presupuesto enviado a ', LOWER(v_nivelNom), ': L ', FORMAT(p_fnMonto, 2), ' (', IFNULL(v_provNom,'proveedor'), ')'), 500),
          p_fiUsuarioId, NOW());
  COMMIT;
  SELECT 200 AS fiCodigo, CONCAT('Presupuesto enviado a ', LOWER(v_nivelNom), ' para su aprobación') AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId, 'presupuesto', v_id, 'nivel', v_nivel) AS fjData;
END$$

-- p_fcAccion: APROBAR (dentro del límite del nivel), RECHAZAR (motivo obligatorio), ESCALAR (motivo obligatorio,
-- pasa al siguiente nivel; el último nivel no escala).
CREATE PROCEDURE sp_ticket_presupuesto_decidir(
  IN p_fiPresupuestoId INT,
  IN p_fiTicketId INT,
  IN p_fcAccion VARCHAR(20),
  IN p_fcComentario VARCHAR(500),
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_estado VARCHAR(20); DECLARE v_monto DECIMAL(14,2); DECLARE v_estadoTicket INT;
  DECLARE v_nivel INT; DECLARE v_nivelNom VARCHAR(100); DECLARE v_limite DECIMAL(14,2);
  DECLARE v_sig INT; DECLARE v_sigNom VARCHAR(100);
  DECLARE v_accion VARCHAR(20); DECLARE v_com VARCHAR(500); DECLARE v_texto VARCHAR(500);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al registrar la decisión' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SET v_accion = UPPER(TRIM(IFNULL(p_fcAccion,'')));
  SET v_com = NULLIF(TRIM(IFNULL(p_fcComentario,'')),'');
  IF v_accion NOT IN ('APROBAR','RECHAZAR','ESCALAR') THEN
    SELECT 400 AS fiCodigo, 'La acción debe ser aprobar, rechazar o escalar' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_accion IN ('RECHAZAR','ESCALAR') AND v_com IS NULL THEN
    SELECT 400 AS fiCodigo, IF(v_accion = 'RECHAZAR', 'Escriba el motivo del rechazo', 'Escriba el motivo para escalar')
           AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  SELECT p.fcEstado, p.fnMonto, t.fiEstadoId, p.fiNivelActual INTO v_estado, v_monto, v_estadoTicket, v_nivel
    FROM ticketpresupuesto p JOIN ticket t ON t.fiId = p.fiTicketId
   WHERE p.fiId = p_fiPresupuestoId AND p.fiTicketId = p_fiTicketId AND p.fbActivo = 1
   FOR UPDATE;
  IF v_estado IS NULL THEN
    ROLLBACK; SELECT 404 AS fiCodigo, 'El presupuesto no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_estado <> 'PENDIENTE' THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'El presupuesto ya fue revisado' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  -- Si el nivel guardado ya no está configurado, decide el siguiente configurado (o el último).
  IF v_nivel IS NULL OR NOT EXISTS (SELECT 1 FROM presupuestonivel WHERE fiNivel = v_nivel AND fbActivo = 1
                                      AND (fiRolId IS NOT NULL OR fiUsuarioId IS NOT NULL)) THEN
    SET v_nivel = IFNULL(fn_presupuesto_nivel_siguiente(IFNULL(v_nivel, 0)),
                         (SELECT MAX(fiNivel) FROM presupuestonivel WHERE fbActivo = 1 AND (fiRolId IS NOT NULL OR fiUsuarioId IS NOT NULL)));
  END IF;
  IF v_nivel IS NULL OR fn_presupuesto_es_aprobador(v_nivel, p_fiUsuarioId) = 0 THEN
    ROLLBACK; SELECT 403 AS fiCodigo, 'No le corresponde revisar este presupuesto en su nivel actual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT fcNombre INTO v_nivelNom FROM presupuestonivel WHERE fiNivel = v_nivel;
  SET v_limite = fn_presupuesto_nivel_limite(v_nivel);
  SET v_sig = fn_presupuesto_nivel_siguiente(v_nivel);

  IF v_accion = 'APROBAR' AND v_limite IS NOT NULL AND v_monto > v_limite THEN
    ROLLBACK; SELECT 409 AS fiCodigo, CONCAT('El monto excede su límite de aprobación (L ', FORMAT(v_limite, 2), '). Escálelo al siguiente nivel.')
           AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_accion = 'ESCALAR' AND v_sig IS NULL THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'Este es el último nivel de aprobación; apruebe o rechace el presupuesto' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  IF v_accion = 'ESCALAR' THEN
    SELECT fcNombre INTO v_sigNom FROM presupuestonivel WHERE fiNivel = v_sig;
    UPDATE ticketpresupuesto SET fiNivelActual = v_sig WHERE fiId = p_fiPresupuestoId;
    SET v_texto = CONCAT('Presupuesto escalado de ', LOWER(v_nivelNom), ' a ', LOWER(v_sigNom), ': L ', FORMAT(v_monto, 2), '. ', v_com);
  ELSE
    UPDATE ticketpresupuesto SET
      fcEstado = IF(v_accion = 'APROBAR', 'APROBADO', 'RECHAZADO'),
      fcComentarioDecision = v_com,
      fiDecididoPor = p_fiUsuarioId, fdDecision = NOW()
    WHERE fiId = p_fiPresupuestoId;
    SET v_texto = CONCAT(IF(v_accion = 'APROBAR', 'Presupuesto aprobado por ', 'Presupuesto rechazado por '), LOWER(v_nivelNom),
                         ': L ', FORMAT(v_monto, 2), IF(v_com IS NULL, '', CONCAT('. ', v_com)));
  END IF;

  INSERT INTO ticketpresupuestopaso (fiPresupuestoId, fiTicketId, fiNivel, fcNivelNombre, fnMonto, fcAccion, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiPresupuestoId, p_fiTicketId, v_nivel, v_nivelNom, v_monto,
          CASE v_accion WHEN 'APROBAR' THEN 'APROBADO' WHEN 'RECHAZAR' THEN 'RECHAZADO' ELSE 'ESCALADO' END,
          v_com, p_fiUsuarioId, NOW());
  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoTicket, v_estadoTicket, LEFT(v_texto, 500), p_fiUsuarioId, NOW());
  COMMIT;
  SELECT 200 AS fiCodigo,
         CASE v_accion WHEN 'APROBAR' THEN 'Presupuesto aprobado' WHEN 'RECHAZAR' THEN 'Presupuesto rechazado'
              ELSE CONCAT('Presupuesto escalado a ', LOWER(v_sigNom)) END AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId, 'presupuesto', p_fiPresupuestoId,
                     'nivel', IF(v_accion = 'ESCALAR', v_sig, v_nivel)) AS fjData;
END$$

-- Usuarios activos con correo que aprueban en el nivel (para avisar al siguiente aprobador).
CREATE PROCEDURE sp_ticket_presupuesto_aprobadores_listar(IN p_fiNivel INT)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('nivel', p_fiNivel) AS fjData;
  SELECT DISTINCT 'JEFATURA' AS fcGrupo, TRIM(u.fcCorreo) AS fcCorreo, u.fcNombre
    FROM presupuestonivel n
    JOIN usuario u ON u.fbActivo = 1 AND (u.fiId = n.fiUsuarioId OR (n.fiRolId IS NOT NULL AND u.fiRolId = n.fiRolId))
   WHERE n.fiNivel = p_fiNivel AND n.fbActivo = 1 AND TRIM(IFNULL(u.fcCorreo,'')) <> '';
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
DELIMITER ;

-- Presupuestos pendientes de antes de la 118: quedan en el primer nivel configurado.
UPDATE ticketpresupuesto SET fiNivelActual = fn_presupuesto_nivel_siguiente(0)
 WHERE fcEstado = 'PENDIENTE' AND fiNivelActual IS NULL AND fbActivo = 1;
