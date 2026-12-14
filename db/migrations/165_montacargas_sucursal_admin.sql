-- 165: pantalla Montacargas > Sucursales (MONTACARGAS_GESTION) para administrar la lista propia del módulo (mig 164).
--  * sp_montacargas_sucursal_admin_listar: la lista del módulo (con su estado propio) + las sucursales del catálogo general
--    que todavía no están en ella (para agregarlas).
--  * sp_montacargas_sucursal_guardar: agrega una sucursal existente, crea una nueva (solo de montacargas) o cambia
--    orden / nombre / activa. El nombre solo se cambia aquí si la sucursal es solo de montacargas; las compartidas
--    con Mantenimiento se renombran en Catálogos. Nunca borra.
-- Idempotente.
SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_montacargas_sucursal_admin_listar;
DROP PROCEDURE IF EXISTS sp_montacargas_sucursal_guardar;

DELIMITER $$

CREATE PROCEDURE sp_montacargas_sucursal_admin_listar()
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  -- 1) Lista del módulo
  SELECT s.fiId, s.fcCodigo, s.fcNombre, ms.fiOrden, ms.fbActivo, ms.fbSoloMontacargas,
         s.fbActivo AS fbActivoCatalogo,
         (SELECT COUNT(*) FROM montacargas m WHERE m.fiSucursalId = s.fiId) AS fiEquipos
  FROM montacargassucursal ms
  JOIN sucursal s ON s.fiId = ms.fiSucursalId
  ORDER BY ms.fbActivo DESC, ms.fiOrden, s.fcNombre;
  -- 2) Sucursales activas del catálogo general que aún no están en la lista
  SELECT s.fiId, s.fcCodigo, s.fcNombre
  FROM sucursal s
  WHERE s.fbActivo = 1 AND s.fcTipo = 'SUCURSAL'
    AND NOT EXISTS (SELECT 1 FROM montacargassucursal ms WHERE ms.fiSucursalId = s.fiId)
  ORDER BY s.fcNombre;
END$$

-- p_fiSucursalId > 0: agrega (si no está) o edita esa sucursal. p_fiSucursalId <= 0: crea una sucursal nueva solo de montacargas.
CREATE PROCEDURE sp_montacargas_sucursal_guardar(
  IN p_fiSucursalId INT, IN p_fcNombre VARCHAR(150), IN p_fiOrden INT, IN p_fbActivo TINYINT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE v_nombre VARCHAR(150);
  DECLARE v_codigo VARCHAR(30);
  DECLARE v_solo TINYINT;
  DECLARE v_orden INT;

  IF NOT EXISTS (
    SELECT 1 FROM usuario u
    JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
    JOIN rolpermiso rp ON rp.fiRolId = r.fiId
    JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1 AND p.fcCodigo = 'MONTACARGAS_GESTION'
    WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1) THEN
    SELECT 403 AS fiCodigo, 'No tiene permiso para administrar las sucursales de montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SET v_nombre = NULLIF(TRIM(IFNULL(p_fcNombre, '')), '');
  SET v_orden = IFNULL(p_fiOrden, 99);
  IF v_orden < 1 OR v_orden > 999 THEN
    SELECT 400 AS fiCodigo, 'El orden debe estar entre 1 y 999' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  IF IFNULL(p_fiSucursalId, 0) <= 0 THEN
    -- Nueva sucursal solo de montacargas
    IF v_nombre IS NULL THEN
      SELECT 400 AS fiCodigo, 'Escriba el nombre de la sucursal nueva' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM sucursal WHERE fcNombre = v_nombre) THEN
      SELECT 400 AS fiCodigo, 'Ya existe una sucursal con ese nombre: agréguela desde la lista' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    SET v_codigo = LEFT(CONCAT('MC_', UPPER(REGEXP_REPLACE(v_nombre, '[^A-Za-z0-9]+', '_'))), 30);
    IF EXISTS (SELECT 1 FROM sucursal WHERE fcCodigo = v_codigo) THEN
      SET v_codigo = LEFT(CONCAT(LEFT(v_codigo, 24), '_', FLOOR(RAND() * 99999)), 30);
    END IF;
    INSERT INTO sucursal (fcCodigo, fcNombre, fcTipo, fiRegionId, fiCreadoPor, fbActivo)
    SELECT v_codigo, v_nombre, 'SUCURSAL', r.fiId, p_fiUsuarioId, 1 FROM region r WHERE r.fcCodigo = 'NORTE';
    SET v_id = LAST_INSERT_ID();
    INSERT INTO montacargassucursal (fiSucursalId, fiOrden, fbSoloMontacargas, fbActivo) VALUES (v_id, v_orden, 1, 1);
    SELECT 200 AS fiCodigo, 'Sucursal creada' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('fiId', v_id) AS fjData; LEAVE proc;
  END IF;

  SET v_id = p_fiSucursalId;
  IF NOT EXISTS (SELECT 1 FROM sucursal WHERE fiId = v_id) THEN
    SELECT 404 AS fiCodigo, 'La sucursal no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM montacargassucursal WHERE fiSucursalId = v_id) THEN
    INSERT INTO montacargassucursal (fiSucursalId, fiOrden, fbSoloMontacargas, fbActivo) VALUES (v_id, v_orden, 0, 1);
    SELECT 200 AS fiCodigo, 'Sucursal agregada a la lista de montacargas' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('fiId', v_id) AS fjData; LEAVE proc;
  END IF;

  SELECT fbSoloMontacargas INTO v_solo FROM montacargassucursal WHERE fiSucursalId = v_id;
  IF v_solo = 1 AND v_nombre IS NOT NULL THEN
    IF EXISTS (SELECT 1 FROM sucursal WHERE fcNombre = v_nombre AND fiId <> v_id) THEN
      SELECT 400 AS fiCodigo, 'Ya existe otra sucursal con ese nombre' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    UPDATE sucursal SET fcNombre = v_nombre, fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId WHERE fiId = v_id;
  END IF;
  UPDATE montacargassucursal SET fiOrden = v_orden, fbActivo = IF(IFNULL(p_fbActivo, 1) = 1, 1, 0) WHERE fiSucursalId = v_id;
  SELECT 200 AS fiCodigo, 'Sucursal guardada' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('fiId', v_id) AS fjData;
END$$

DELIMITER ;

CALL sp_migracion_registrar(165, '165_montacargas_sucursal_admin');
