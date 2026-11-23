-- 141 (punto 17): lista de materiales a compras.
--  * parametro CORREO_COMPRAS (vacío por defecto).
--  * ticket.fdEnvioCompras / ticket.fdOrdenCompra para medir el tiempo de compras.
--  * sp_ticket_compras_marcar_envio / sp_ticket_compras_marcar_orden.
-- Callers: TicketRepositorio.ComprasMarcar*; TicketServicio.EnviarMaterialesAComprasAsync / SubirAdjuntoAsync(COMPRA).
-- Idempotente.

SET NAMES utf8mb4;

INSERT IGNORE INTO parametro (fcClave, fcValor, fcDescripcion, fbActivo) VALUES
  ('CORREO_COMPRAS', '', 'Correo de Compras para la lista de materiales (Excel). Vacío = no se envía hasta configurarlo', 1);

ALTER TABLE ticket
  ADD COLUMN IF NOT EXISTS fdEnvioCompras DATETIME NULL COMMENT 'Fecha en que se envió la lista de materiales a Compras' AFTER fnCostoProveedor,
  ADD COLUMN IF NOT EXISTS fdOrdenCompra DATETIME NULL COMMENT 'Fecha en que Compras subió la orden de venta/compra' AFTER fdEnvioCompras;

DROP PROCEDURE IF EXISTS sp_ticket_compras_marcar_envio;
DROP PROCEDURE IF EXISTS sp_ticket_compras_marcar_orden;

DELIMITER $$

CREATE PROCEDURE sp_ticket_compras_marcar_envio(
  IN p_fiTicketId INT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_n INT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al registrar el envío a compras' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF p_fiTicketId IS NULL OR p_fiTicketId <= 0 OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT COUNT(*) INTO v_n FROM ticketmaterial WHERE fiTicketId = p_fiTicketId AND fbActivo = 1;
  IF v_n = 0 THEN
    SELECT 400 AS fiCodigo, 'Agregue al menos un material antes de enviar a compras' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  UPDATE ticket
     SET fdEnvioCompras = IFNULL(fdEnvioCompras, NOW()),
         fdModificado = NOW(),
         fiModificadoPor = p_fiUsuarioId
   WHERE fiId = p_fiTicketId;
  COMMIT;

  SELECT 200 AS fiCodigo, 'Envío a compras registrado' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId, 'materiales', v_n) AS fjData;
END$$

CREATE PROCEDURE sp_ticket_compras_marcar_orden(
  IN p_fiTicketId INT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al registrar la orden de compra' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF p_fiTicketId IS NULL OR p_fiTicketId <= 0 OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  UPDATE ticket
     SET fdOrdenCompra = IFNULL(fdOrdenCompra, NOW()),
         fdModificado = NOW(),
         fiModificadoPor = p_fiUsuarioId
   WHERE fiId = p_fiTicketId;
  COMMIT;

  SELECT 200 AS fiCodigo, 'Orden de compra registrada' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId) AS fjData;
END$$

DELIMITER ;
