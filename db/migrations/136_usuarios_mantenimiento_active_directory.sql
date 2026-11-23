-- 136: usuarios de Active Directory del equipo de Mantenimiento (creados en 130).
-- Solo asigna si aún no tienen uno, para no pisar cambios hechos desde Seguridad > Usuarios.
-- Idempotente.

SET NAMES utf8mb4;

UPDATE usuario SET fcActiveDirectory = 'luis.irias'
 WHERE fcUsuario = 'luis' AND fcActiveDirectory IS NULL;

UPDATE usuario SET fcActiveDirectory = 'carlos.euceda'
 WHERE fcUsuario = 'carlos.euceda' AND fcActiveDirectory IS NULL;

UPDATE usuario SET fcActiveDirectory = 'alejandro.velasquez'
 WHERE fcUsuario = 'alejandro' AND fcActiveDirectory IS NULL;

UPDATE usuario SET fcActiveDirectory = 'ingenierosr.mantenimiento'
 WHERE fcUsuario = 'pedro' AND fcActiveDirectory IS NULL;
