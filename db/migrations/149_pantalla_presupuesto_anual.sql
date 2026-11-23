-- 149_pantalla_presupuesto_anual.sql
-- FACTS (GateGuard):
-- 1) Callers: Pantallas.PresupuestoAnual (constante nueva al final de Pantallas.cs);
--    Seguridad/roles usan pantalla.fcCodigo; usuario agregará menú en _Sidebar (no lo edita este agente).
--    Catálogo HTTP: CatalogosController tipo=presupuestosanuales con [RequierePermiso(Pantallas.Catalogos)]
--    o Pantallas.PresupuestoAnual si se segmenta.
-- 2) Confirm: Grep PRESUPUESTO_ANUAL = 0 coincidencias; Glob 149*.sql vacío; pantalla schema en 01_seguridad_tablas.sql.
-- 3) Schema: pantalla(fcCodigo VARCHAR50, fcNombre, fcDescripcion, fiOrden, fbActivo); rolpantalla(fiRolId, fiPantallaId, fbActivo).
-- 4) User verbatim: "NO edites Views/Shared/_Sidebar.cshtml: dime qué entrada de menú y pantalla necesitas y yo la agrego.
--    En FM.Programacion/Constantes/Pantallas.cs solo agrega constantes al final. ... Migraciones: usa solo 144 a 149."
-- Idempotente.

SET NAMES utf8mb4;

INSERT INTO pantalla (fcCodigo, fcNombre, fcDescripcion, fiOrden, fbActivo)
SELECT 'PRESUPUESTO_ANUAL', 'Presupuesto anual', 'Carga de montos aprobados por año, sucursal y categoría', 85, 1
FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM pantalla WHERE fcCodigo = 'PRESUPUESTO_ANUAL');

INSERT INTO rolpermiso (fiRolId, fiPantallaId)
SELECT r.fiId, p.fiId
FROM rol r
CROSS JOIN pantalla p
WHERE r.fcCodigo = 'ADMIN' AND p.fcCodigo = 'PRESUPUESTO_ANUAL'
  AND NOT EXISTS (
    SELECT 1 FROM rolpermiso rp WHERE rp.fiRolId = r.fiId AND rp.fiPantallaId = p.fiId
  );
