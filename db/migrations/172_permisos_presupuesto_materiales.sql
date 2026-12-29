-- 172_permisos_presupuesto_materiales.sql
-- "Registrar presupuesto" y "Agregar material" del detalle del ticket dependen de un permiso por rol
-- (Seguridad → Permisos) y ya no del código del rol. Los usa TicketServicio.CalcularAcciones.
-- No son opciones de menú: _Sidebar solo pinta las pantallas que nombra.
-- Los SP de materiales y presupuesto no validan el rol (lo hace TicketServicio), así que no cambian.
-- Los roles se asignan solo la primera vez: si luego se quita uno desde Seguridad, repetir el script no lo devuelve.
SET NAMES utf8mb4;

INSERT IGNORE INTO pantalla (fcCodigo, fcNombre, fcDescripcion, fiOrden, fbActivo)
VALUES
  ('TICKET_PRESUPUESTO', 'Registrar presupuesto del proveedor', 'Registrar el presupuesto y la cotización del proveedor en el ticket', 7, 1),
  ('TICKET_MATERIALES', 'Agregar materiales al ticket', 'Agregar o quitar materiales del ticket y enviarlos a Compras', 7, 1);

INSERT IGNORE INTO rolpermiso (fiRolId, fiPantallaId)
SELECT r.fiId, p.fiId
FROM rol r
CROSS JOIN pantalla p
WHERE r.fcCodigo IN ('ADMIN', 'MANTENIMIENTO', 'JEFATURA')
  AND p.fcCodigo IN ('TICKET_PRESUPUESTO', 'TICKET_MATERIALES')
  AND NOT EXISTS (SELECT 1 FROM rolpermiso x WHERE x.fiPantallaId = p.fiId);

CALL sp_migracion_registrar(172, '172_permisos_presupuesto_materiales');
