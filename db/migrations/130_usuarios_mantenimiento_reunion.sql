-- 130 (reunión 2026-11-19): usuarios del equipo de Mantenimiento que participan en el flujo.
--  * Pedro (encargado, contrata externos) = nivel 1 de aprobación de presupuestos.
--  * Carlos Euceda (jefe) = JEFATURA, nivel 2.  Luis (gerente de Mantenimiento) = GERENCIA, nivel 3.
--  * Alejandro = MANTENIMIENTO.
--  * fcActiveDirectory queda NULL: se asigna después (Seguridad > Usuarios) y con eso ya pueden entrar por AD.
--    Nombres completos, correos y cargos se completan desde la misma pantalla.
-- Idempotente: no duplica ni pisa usuarios ya creados.

SET NAMES utf8mb4;

INSERT IGNORE INTO usuario (fcUsuario, fcNombre, fcCargo, fiRolId, fbEsLocal, fbActivo)
SELECT 'luis', 'Luis', 'Gerente de Mantenimiento', fiId, 0, 1 FROM rol WHERE fcCodigo = 'GERENCIA';

INSERT IGNORE INTO usuario (fcUsuario, fcNombre, fcCargo, fiRolId, fbEsLocal, fbActivo)
SELECT 'carlos.euceda', 'Carlos Euceda', 'Jefe de Mantenimiento', fiId, 0, 1 FROM rol WHERE fcCodigo = 'JEFATURA';

INSERT IGNORE INTO usuario (fcUsuario, fcNombre, fcCargo, fiRolId, fbEsLocal, fbActivo)
SELECT 'pedro', 'Pedro', 'Encargado de Mantenimiento', fiId, 0, 1 FROM rol WHERE fcCodigo = 'MANTENIMIENTO';

INSERT IGNORE INTO usuario (fcUsuario, fcNombre, fcCargo, fiRolId, fbEsLocal, fbActivo)
SELECT 'alejandro', 'Alejandro', 'Mantenimiento', fiId, 0, 1 FROM rol WHERE fcCodigo = 'MANTENIMIENTO';

-- Jefe directo (solo si aún no tiene uno).
UPDATE usuario u JOIN usuario j ON j.fcUsuario = 'luis'
   SET u.fiJefeId = j.fiId
 WHERE u.fcUsuario = 'carlos.euceda' AND u.fiJefeId IS NULL;

UPDATE usuario u JOIN usuario j ON j.fcUsuario = 'carlos.euceda'
   SET u.fiJefeId = j.fiId
 WHERE u.fcUsuario IN ('pedro', 'alejandro') AND u.fiJefeId IS NULL;

-- Nivel 1 de aprobación = Pedro (solo si el nivel aún no tiene rol ni usuario asignado).
UPDATE presupuestonivel n JOIN usuario u ON u.fcUsuario = 'pedro'
   SET n.fiUsuarioId = u.fiId, n.fiRolId = NULL
 WHERE n.fiNivel = 1 AND n.fiUsuarioId IS NULL AND n.fiRolId IS NULL;
