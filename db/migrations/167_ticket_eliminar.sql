-- 167: el solicitante puede eliminar su ticket mientras está en RECIBIDO (nadie lo ha evaluado).
--  * Borrado lógico: ticket.fbActivo = 0. Listas, bandejas, reportes, SLA y correos ya filtran t.fbActivo = 1,
--    y sp_ticket_puede_ver responde 404, así que el ticket desaparece del sistema sin perder datos.
--  * Solo el solicitante (fiSolicitanteId) y solo en RECIBIDO. Queda quién y cuándo en fiModificadoPor / fdModificado.
-- Idempotente.
SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_ticket_eliminar;

DELIMITER $$

CREATE PROCEDURE sp_ticket_eliminar(IN p_fiTicketId INT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_sol INT;
  DECLARE v_estado VARCHAR(30);
  DECLARE v_numero VARCHAR(30);

  SELECT t.fiSolicitanteId, e.fcCodigo, t.fcNumero INTO v_sol, v_estado, v_numero
  FROM ticket t
  JOIN estado e ON e.fiId = t.fiEstadoId
  WHERE t.fiId = p_fiTicketId AND t.fbActivo = 1;

  IF v_numero IS NULL THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_sol IS NULL OR v_sol <> IFNULL(p_fiUsuarioId, 0) THEN
    SELECT 403 AS fiCodigo, 'Solo el solicitante puede eliminar el ticket' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_estado <> 'RECIBIDO' THEN
    SELECT 409 AS fiCodigo, 'Solo se puede eliminar mientras el ticket está en Recibido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  UPDATE ticket
  SET fbActivo = 0, fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
  WHERE fiId = p_fiTicketId AND fbActivo = 1;

  SELECT 200 AS fiCodigo, CONCAT('Ticket ', v_numero, ' eliminado') AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId) AS fjData;
END$$

DELIMITER ;

CALL sp_migracion_registrar(167, '167_ticket_eliminar');
