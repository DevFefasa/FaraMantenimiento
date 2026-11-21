-- 120: materiales del ticket en lote + parámetro de lista de precios de autoconsumo SAP.
-- Bodega (fcBodega) sigue en ticketmaterial pero Mantenimiento ya no la elige (queda NULL; Compras la usará después).
-- NO redefine sp_ticket_obtener ni sp_ticket_crear.
-- Idempotente.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/120_materiales_lote_precio_autoconsumo.sql

SET NAMES utf8mb4;

-- Lista de precios SAP de autoconsumo (no la de venta a clientes). Vacía hasta confirmar el número.
INSERT IGNORE INTO parametro (fcClave, fcValor, fcDescripcion, fbActivo) VALUES
  ('SAP_LISTA_PRECIO_AUTOCONSUMO', '', 'Número de lista de precios SAP para autoconsumo (vacío = no mostrar precio)', 1);

DROP PROCEDURE IF EXISTS sp_ticket_material_guardar_lote;
DELIMITER $$
-- p_fjMateriales: JSON array [{"c":"CODIGO","d":"descripcion","q":1.5,"u":"Unidad","p":0}, ...]
-- c = código SAP (opcional), d = descripción (obligatoria), q = cantidad, u = unidad, p = costo unitario.
-- fcBodega se guarda siempre NULL (la elige Compras después).
CREATE PROCEDURE sp_ticket_material_guardar_lote(
  IN p_fiTicketId INT,
  IN p_fjMateriales LONGTEXT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_n INT DEFAULT 0;
  DECLARE v_i INT DEFAULT 0;
  DECLARE v_cod VARCHAR(50);
  DECLARE v_desc VARCHAR(250);
  DECLARE v_cant DECIMAL(12,2);
  DECLARE v_und VARCHAR(30);
  DECLARE v_costo DECIMAL(14,2);
  DECLARE v_total DECIMAL(14,2);
  DECLARE v_ids JSON DEFAULT JSON_ARRAY();
  DECLARE v_id INT;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar los materiales' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF p_fiTicketId IS NULL OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  IF p_fjMateriales IS NULL OR TRIM(p_fjMateriales) = '' OR JSON_VALID(p_fjMateriales) = 0 THEN
    SELECT 400 AS fiCodigo, 'No se recibieron materiales válidos' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SET v_n = IFNULL(JSON_LENGTH(p_fjMateriales), 0);
  IF v_n <= 0 THEN
    SELECT 400 AS fiCodigo, 'Agregue al menos un material' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  -- Validación previa (sin escribir)
  SET v_i = 0;
  WHILE v_i < v_n DO
    SET v_desc = TRIM(IFNULL(JSON_UNQUOTE(JSON_EXTRACT(p_fjMateriales, CONCAT('$[', v_i, '].d'))), ''));
    SET v_cant = CAST(IFNULL(JSON_EXTRACT(p_fjMateriales, CONCAT('$[', v_i, '].q')), 0) AS DECIMAL(12,2));
    SET v_costo = CAST(IFNULL(JSON_EXTRACT(p_fjMateriales, CONCAT('$[', v_i, '].p')), 0) AS DECIMAL(14,2));
    IF v_desc = '' OR v_desc = 'null' THEN
      SELECT 400 AS fiCodigo, CONCAT('La descripción es obligatoria en la fila ', v_i + 1) AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    IF v_cant IS NULL OR v_cant <= 0 THEN
      SELECT 400 AS fiCodigo, CONCAT('La cantidad debe ser mayor a cero en la fila ', v_i + 1) AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    IF v_costo IS NULL OR v_costo < 0 THEN
      SELECT 400 AS fiCodigo, CONCAT('El costo no puede ser negativo en la fila ', v_i + 1) AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    SET v_i = v_i + 1;
  END WHILE;

  START TRANSACTION;
  SET v_i = 0;
  WHILE v_i < v_n DO
    SET v_cod = NULLIF(TRIM(IFNULL(JSON_UNQUOTE(JSON_EXTRACT(p_fjMateriales, CONCAT('$[', v_i, '].c'))), '')), '');
    IF v_cod = 'null' THEN SET v_cod = NULL; END IF;
    SET v_desc = TRIM(IFNULL(JSON_UNQUOTE(JSON_EXTRACT(p_fjMateriales, CONCAT('$[', v_i, '].d'))), ''));
    SET v_cant = CAST(IFNULL(JSON_EXTRACT(p_fjMateriales, CONCAT('$[', v_i, '].q')), 1) AS DECIMAL(12,2));
    SET v_und = NULLIF(TRIM(IFNULL(JSON_UNQUOTE(JSON_EXTRACT(p_fjMateriales, CONCAT('$[', v_i, '].u'))), '')), '');
    IF v_und = 'null' THEN SET v_und = NULL; END IF;
    SET v_costo = CAST(IFNULL(JSON_EXTRACT(p_fjMateriales, CONCAT('$[', v_i, '].p')), 0) AS DECIMAL(14,2));
    SET v_total = ROUND(v_cant * IFNULL(v_costo, 0), 2);

    INSERT INTO ticketmaterial (fiTicketId, fcCodigoSap, fcBodega, fcDescripcion, fnCantidad, fcUnidad, fnCostoUnitario, fnTotal, fiCreadoPor, fbActivo)
    VALUES (p_fiTicketId, v_cod, NULL, v_desc, v_cant, v_und, IFNULL(v_costo, 0), v_total, p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID();
    SET v_ids = JSON_ARRAY_APPEND(v_ids, '$', v_id);
    SET v_i = v_i + 1;
  END WHILE;

  UPDATE ticket SET
    fnCostoMateriales = (SELECT IFNULL(SUM(fnTotal), 0) FROM ticketmaterial WHERE fiTicketId = p_fiTicketId AND fbActivo = 1),
    fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
  WHERE fiId = p_fiTicketId;

  COMMIT;
  SELECT 200 AS fiCodigo, 'Materiales guardados correctamente' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId, 'ticketmaterial', v_ids, 'cantidad', v_n) AS fjData;
END$$
DELIMITER ;
