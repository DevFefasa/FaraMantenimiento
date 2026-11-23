-- Etapa 2, punto 20: pantalla del Dashboard de tiempos.
-- Se asigna a los roles que ya ven DASHBOARD. Solo la primera vez: si luego se
-- quita un rol desde Seguridad, volver a correr este script no lo devuelve.
SET NAMES utf8mb4;

INSERT IGNORE INTO pantalla (fcCodigo, fcNombre, fcDescripcion, fiOrden, fbActivo)
VALUES ('DASHBOARD_TIEMPOS', 'Dashboard de tiempos', 'Tiempos de resolución, tickets abiertos y duración por etapa', 1, 1);

INSERT IGNORE INTO rolpermiso (fiRolId, fiPantallaId)
SELECT rp.fiRolId, nueva.fiId
FROM rolpermiso rp
INNER JOIN pantalla base ON base.fiId = rp.fiPantallaId AND base.fcCodigo = 'DASHBOARD'
INNER JOIN pantalla nueva ON nueva.fcCodigo = 'DASHBOARD_TIEMPOS'
WHERE NOT EXISTS (SELECT 1 FROM rolpermiso x WHERE x.fiPantallaId = nueva.fiId);
