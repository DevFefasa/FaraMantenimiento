-- 153: los puntos de ruido del checklist se responden Sí / No (audios de montacargas).
-- fcRespuesta: BUENO_MALO o SI_NO. Se guarda igual: en SI_NO, MALO = sí tiene, BUENO = no tiene.
-- Idempotente.
SET NAMES utf8mb4;

ALTER TABLE montacargasopcion
  ADD COLUMN IF NOT EXISTS fcRespuesta VARCHAR(20) NOT NULL DEFAULT 'BUENO_MALO' COMMENT 'BUENO_MALO o SI_NO (MALO = sí tiene)' AFTER fcNombre;

UPDATE montacargasopcion SET fcRespuesta = 'SI_NO', fdModificado = NOW()
 WHERE fcRespuesta <> 'SI_NO'
   AND ((fcGrupo = 'CHK_HIDRAULICO' AND fcCodigo = 'RUIDOS_ANORMALES') OR (fcGrupo = 'CHK_MOTOR' AND fcCodigo = 'RUIDOS_MOTOR'));

DROP PROCEDURE IF EXISTS sp_montacargas_opcion_listar;
DROP PROCEDURE IF EXISTS sp_montacargas_registro_obtener;
DELIMITER $$
CREATE PROCEDURE sp_montacargas_opcion_listar()
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT fiId, fcGrupo, fcCodigo, fcNombre, fcRespuesta, fiOrden, fbObligatorio
  FROM montacargasopcion WHERE fbActivo = 1
  ORDER BY fcGrupo, fiOrden, fcNombre;
END$$

CREATE PROCEDURE sp_montacargas_registro_obtener(IN p_fiId INT)
proc: BEGIN
  IF NOT EXISTS (SELECT 1 FROM montacargasregistro WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El registro no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT r.*, m.fcCodigo AS fcMontacargasCodigo, m.fcNombre AS fcMontacargasNombre,
         s.fcNombre AS fcSucursalNombre, ub.fcNombre AS fcUbicacionNombre, u.fcNombre AS fcUsuarioNombre,
         mt.fcNombre AS fcMotivoTrasladoNombre, c.fcNombre AS fcCondicionNombre, c.fcCodigo AS fcCondicionCodigo,
         so.fcNombre AS fcSucursalOrigenNombre, sd.fcNombre AS fcSucursalDestinoNombre, t.fcNumero AS fcTicketNumero
  FROM montacargasregistro r
  JOIN montacargas m ON m.fiId = r.fiMontacargasId
  JOIN sucursal s ON s.fiId = r.fiSucursalId
  LEFT JOIN ubicacion ub ON ub.fiId = r.fiUbicacionId
  JOIN usuario u ON u.fiId = r.fiUsuarioId
  LEFT JOIN montacargasopcion mt ON mt.fiId = r.fiMotivoTrasladoId
  LEFT JOIN montacargasopcion c ON c.fiId = r.fiCondicionId
  LEFT JOIN sucursal so ON so.fiId = r.fiSucursalOrigenId
  LEFT JOIN sucursal sd ON sd.fiId = r.fiSucursalDestinoId
  LEFT JOIN ticket t ON t.fiId = r.fiTicketId
  WHERE r.fiId = p_fiId;
  SELECT d.fiOpcionId, o.fcGrupo, o.fcCodigo, o.fcNombre, o.fcRespuesta, o.fiOrden, d.fcValor
  FROM montacargasregistrodetalle d
  JOIN montacargasopcion o ON o.fiId = d.fiOpcionId
  WHERE d.fiRegistroId = p_fiId
  ORDER BY o.fcGrupo, o.fiOrden;
END$$
DELIMITER ;
