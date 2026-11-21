-- 124 (respuesta 2026-11-20): ADMIN puede APROBAR cualquier monto en cualquier nivel (sin límite).
--  * sp_ticket_presupuesto_decidir (parte de la versión de la 118): el límite del nivel no aplica a ADMIN.
--    Los demás aprobadores siguen sujetos al límite de su nivel. Rechazar/escalar sin cambios.
--  * Se puede escalar como ADMIN igual que antes (fn_presupuesto_es_aprobador de la 119).
-- Idempotente.

SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_ticket_presupuesto_decidir;
DELIMITER $$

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
  DECLARE v_esAdmin TINYINT DEFAULT 0;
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

  -- ADMIN (mig 124) aprueba cualquier monto: el límite del nivel no le aplica.
  SELECT IF(COUNT(*) > 0, 1, 0) INTO v_esAdmin FROM usuario u JOIN rol r ON r.fiId = u.fiRolId
   WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1 AND r.fcCodigo = 'ADMIN';
  IF v_accion = 'APROBAR' AND v_esAdmin = 0 AND v_limite IS NOT NULL AND v_monto > v_limite THEN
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
DELIMITER ;
