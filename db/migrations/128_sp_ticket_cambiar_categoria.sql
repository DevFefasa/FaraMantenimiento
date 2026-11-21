-- 128 (reunión 2026-11-20: Mantenimiento clasifica al evaluar): establecer o corregir la categoría del ticket.
--  * sp_ticket_cambiar_categoria: categoría opcional (NULL = sin asignar), corregible mientras el ticket no esté
--    resuelto/cerrado. Deja historial: "Categoría establecida: X", "Cambio de categoría: A → B" o "Categoría quitada".
--  * Aprobar sin prioridad se bloquea en TicketServicio (regla del flujo), no aquí.
-- Idempotente.

SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_ticket_cambiar_categoria;
DELIMITER $$
CREATE PROCEDURE sp_ticket_cambiar_categoria(
  IN p_fiTicketId INT,
  IN p_fiCategoriaId INT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_estadoId INT; DECLARE v_estadoCod VARCHAR(30); DECLARE v_final TINYINT;
  DECLARE v_catAnt INT; DECLARE v_cat INT; DECLARE v_histId INT; DECLARE v_texto VARCHAR(500);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al cambiar la categoría' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SET v_cat = NULLIF(p_fiCategoriaId, 0);
  IF p_fiTicketId IS NULL OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_cat IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categoria WHERE fiId = v_cat AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La categoría no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  SELECT t.fiEstadoId, e.fcCodigo, e.fbFinal, t.fiCategoriaId INTO v_estadoId, v_estadoCod, v_final, v_catAnt
    FROM ticket t JOIN estado e ON e.fiId = t.fiEstadoId
   WHERE t.fiId = p_fiTicketId
   FOR UPDATE;
  IF v_estadoCod IN ('RESUELTO','VALIDADO','CERRADO','RECHAZADO') OR v_final = 1 THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'No se puede cambiar la categoría en el estado actual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF (v_catAnt <=> v_cat) THEN
    ROLLBACK; SELECT 200 AS fiCodigo, 'La categoría no cambió' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('ticket', p_fiTicketId) AS fjData; LEAVE proc;
  END IF;

  UPDATE ticket SET fiCategoriaId = v_cat, fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId WHERE fiId = p_fiTicketId;
  SET v_texto = CASE
    WHEN v_cat IS NULL THEN CONCAT('Categoría quitada (era ', IFNULL((SELECT fcNombre FROM categoria WHERE fiId = v_catAnt), '—'), ')')
    WHEN v_catAnt IS NULL THEN CONCAT('Categoría establecida: ', (SELECT fcNombre FROM categoria WHERE fiId = v_cat))
    ELSE CONCAT('Cambio de categoría: ', IFNULL((SELECT fcNombre FROM categoria WHERE fiId = v_catAnt), '—'), ' → ',
                (SELECT fcNombre FROM categoria WHERE fiId = v_cat))
  END;
  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoId, v_estadoId, LEFT(v_texto, 500), p_fiUsuarioId, NOW());
  SET v_histId = LAST_INSERT_ID();
  COMMIT;
  SELECT 200 AS fiCodigo, CASE WHEN v_cat IS NULL THEN 'Categoría quitada' WHEN v_catAnt IS NULL THEN 'Categoría establecida correctamente'
                               ELSE 'Categoría actualizada correctamente' END AS fcMensaje,
         1 AS fbSucces, JSON_OBJECT('ticket', p_fiTicketId, 'ticketestado', JSON_ARRAY(v_histId)) AS fjData;
END$$
DELIMITER ;
