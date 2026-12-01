/*
 * FaraExcel: descarga una tabla HTML como .xlsx real, en el navegador y sin librerías.
 * Uso: FaraExcel.descargar(tabla, filas, nombre)
 *   - tabla:  <table> (el encabezado sale de thead; si no hay, de la primera fila con solo <th>)
 *   - filas:  arreglo de <tr> a exportar; null/undefined = todas las filas de datos del tbody
 *             (se omiten las filas de mensaje de un solo td, p. ej. "Sin registros")
 *   - nombre: nombre base del archivo (se limpia y se le agrega _yyyyMMdd_HHmm.xlsx)
 * Devuelve true si inició la descarga.
 *
 * Columnas excluidas: th con clase fara-col-accion, vacío o "Acciones".
 * Valor de celda: data-excel; si no, los textos de la celda unidos con un espacio (sin button, select, input,
 * textarea, script, style ni .visually-hidden); si queda vacío, el title o aria-label del primer hijo que lo tenga.
 * "—" = vacío.
 * Tipos: dd/MM/yyyy y dd/MM/yyyy HH:mm = fecha de Excel; "L 1,234.50" y números simples = número (sin ceros a la
 * izquierda, máx. 15 dígitos); todo lo demás = texto (inlineStr). Nunca se escriben fórmulas.
 * Formato: ZIP sin compresión (CRC32) + OOXML mínimo. Primera fila en negrita y congelada, autofiltro, ancho 8-60.
 */
(function () {
    'use strict';

    var MAX_TEXTO = 32767;
    var MIME = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

    // Estilos (cellXfs): 0 normal, 1 encabezado en negrita, 2 fecha, 3 fecha y hora, 4 número con 2 decimales y miles
    var S_NORMAL = 0, S_ENCABEZADO = 1, S_FECHA = 2, S_FECHAHORA = 3, S_MONEDA = 4;

    // ---------- Texto ----------

    function colapsar(s) { return String(s == null ? '' : s).replace(/\s+/g, ' ').trim(); }

    /** Quita caracteres no válidos en XML 1.0 (controles y sustitutos sueltos) y limita a 32767. */
    function limpiar(s) {
        s = String(s == null ? '' : s);
        var out = '';
        for (var i = 0; i < s.length; i++) {
            var c = s.charCodeAt(i);
            if (c === 0x9 || c === 0xA || c === 0xD || (c >= 0x20 && c <= 0xD7FF) || (c >= 0xE000 && c <= 0xFFFD)) {
                out += s.charAt(i);
            } else if (c >= 0xD800 && c <= 0xDBFF) {
                var n = s.charCodeAt(i + 1);
                if (n >= 0xDC00 && n <= 0xDFFF) { out += s.charAt(i) + s.charAt(i + 1); i++; }
            }
        }
        return out.length > MAX_TEXTO ? out.slice(0, MAX_TEXTO) : out;
    }

    function esc(s) {
        return limpiar(s)
            .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
            .replace(/"/g, '&quot;').replace(/'/g, '&apos;');
    }

    var EXCLUIDOS = 'button, select, input, textarea, script, style, .visually-hidden';

    function excluido(el) {
        return el.nodeType === 1 && el.matches && el.matches(EXCLUIDOS);
    }

    function recogerTextos(nodo, lista) {
        for (var n = nodo.firstChild; n; n = n.nextSibling) {
            if (n.nodeType === 3) {
                var t = colapsar(n.nodeValue);
                if (t) lista.push(t);
            } else if (n.nodeType === 1 && !excluido(n)) {
                recogerTextos(n, lista);
            }
        }
    }

    function textoVisible(celda) {
        var lista = [];
        recogerTextos(celda, lista);
        return colapsar(lista.join(' '));
    }

    function etiquetaOculta(celda) {
        var hijos = celda.querySelectorAll('[title], [aria-label]');
        for (var i = 0; i < hijos.length; i++) {
            var v = colapsar(hijos[i].getAttribute('title') || hijos[i].getAttribute('aria-label'));
            if (v) return v;
        }
        return '';
    }

    function valorCelda(celda) {
        if (!celda) return '';
        var v;
        var de = celda.getAttribute('data-excel');
        if (de !== null) {
            v = String(de).trim();
        } else {
            v = textoVisible(celda);
            if (!v) v = etiquetaOculta(celda);
        }
        return v === '—' ? '' : v;
    }

    // ---------- Tipos ----------

    var RE_FECHA = /^(\d{2})\/(\d{2})\/(\d{4})(?: (\d{2}):(\d{2}))?$/;
    var RE_MONEDA = /^L\s*(-?(?:0|[1-9]\d{0,2}(?:,\d{3})+|[1-9]\d*)(?:\.\d+)?)$/;
    var RE_NUMERO = /^-?(?:0|[1-9]\d*)(?:\.\d+)?$/;

    function digitos(s) { return s.replace(/\D/g, '').length; }

    /** Devuelve { t: 'e'|'n'|'s', v: valor, s: estilo }. */
    function clasificar(v) {
        if (!v) return { t: 'e' };
        var m = RE_FECHA.exec(v);
        if (m) {
            var d = +m[1], mo = +m[2], y = +m[3];
            var conHora = m[4] !== undefined;
            var h = conHora ? +m[4] : 0, mi = conHora ? +m[5] : 0;
            var f = new Date(Date.UTC(y, mo - 1, d));
            var valida = y >= 1900 && f.getUTCFullYear() === y && f.getUTCMonth() === mo - 1 && f.getUTCDate() === d &&
                h <= 23 && mi <= 59;
            if (valida) {
                var serial = (f.getTime() - Date.UTC(1899, 11, 30)) / 86400000;
                // Excel cuenta un 29/02/1900 inexistente: antes del 01/03/1900 el serial no coincide, se deja como texto.
                if (serial >= 61) {
                    serial += (h * 60 + mi) / 1440;
                    return {
                        t: 'n',
                        v: conHora ? serial.toFixed(10).replace(/\.?0+$/, '') : String(serial),
                        s: conHora ? S_FECHAHORA : S_FECHA
                    };
                }
            }
            return { t: 's', v: v };
        }
        m = RE_MONEDA.exec(v);
        if (m) {
            var num = m[1].replace(/,/g, '');
            if (digitos(num) <= 15) return { t: 'n', v: num, s: S_MONEDA };
            return { t: 's', v: v };
        }
        if (RE_NUMERO.test(v) && digitos(v) <= 15) return { t: 'n', v: v, s: S_NORMAL };
        return { t: 's', v: v };
    }

    // ---------- Hoja ----------

    function letraColumna(i) {
        var s = '';
        for (i += 1; i > 0; i = Math.floor((i - 1) / 26)) s = String.fromCharCode(65 + ((i - 1) % 26)) + s;
        return s;
    }

    function celdaXml(ref, valor) {
        var c = clasificar(valor);
        if (c.t === 'e') return '';
        if (c.t === 'n') return '<c r="' + ref + '" s="' + c.s + '"><v>' + c.v + '</v></c>';
        return '<c r="' + ref + '" t="inlineStr"><is><t xml:space="preserve">' + esc(c.v) + '</t></is></c>';
    }

    function celdaEncabezado(ref, texto) {
        if (!texto) return '';
        return '<c r="' + ref + '" s="' + S_ENCABEZADO + '" t="inlineStr"><is><t xml:space="preserve">' + esc(texto) + '</t></is></c>';
    }

    function anchoDe(valor) {
        var max = 0;
        String(valor).split(/\r?\n/).forEach(function (l) { if (l.length > max) max = l.length; });
        return max;
    }

    function hojaXml(encabezados, matriz) {
        var nCols = encabezados.length;
        var anchos = encabezados.map(function (h) { return anchoDe(h) + 2; });
        var filasXml = [];

        var fila1 = '<row r="1">';
        encabezados.forEach(function (h, c) { fila1 += celdaEncabezado(letraColumna(c) + '1', h); });
        filasXml.push(fila1 + '</row>');

        matriz.forEach(function (fila, r) {
            var nro = r + 2;
            var x = '<row r="' + nro + '">';
            fila.forEach(function (valor, c) {
                var clase = clasificar(valor);
                var largo = clase.t === 'n' ? Math.max(String(valor).length, 10) : anchoDe(valor);
                if (largo + 2 > anchos[c]) anchos[c] = largo + 2;
                x += celdaXml(letraColumna(c) + nro, valor);
            });
            filasXml.push(x + '</row>');
        });

        var cols = '<cols>' + anchos.map(function (a, i) {
            var w = Math.max(8, Math.min(60, a));
            return '<col min="' + (i + 1) + '" max="' + (i + 1) + '" width="' + w + '" customWidth="1"/>';
        }).join('') + '</cols>';

        var ultima = letraColumna(nCols - 1) + (matriz.length + 1);
        return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
            '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">' +
            '<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>' +
            '<selection pane="bottomLeft" activeCell="A2" sqref="A2"/></sheetView></sheetViews>' +
            '<sheetFormatPr defaultRowHeight="15"/>' + cols +
            '<sheetData>' + filasXml.join('') + '</sheetData>' +
            '<autoFilter ref="A1:' + ultima + '"/></worksheet>';
    }

    function archivosXlsx(encabezados, matriz) {
        var colFinal = letraColumna(encabezados.length - 1);
        var rango = 'Datos!$A$1:$' + colFinal + '$' + (matriz.length + 1);
        return [
            ['[Content_Types].xml',
                '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
                '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">' +
                '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>' +
                '<Default Extension="xml" ContentType="application/xml"/>' +
                '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>' +
                '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>' +
                '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>' +
                '</Types>'],
            ['_rels/.rels',
                '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
                '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' +
                '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>' +
                '</Relationships>'],
            ['xl/workbook.xml',
                '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
                '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" ' +
                'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">' +
                '<sheets><sheet name="Datos" sheetId="1" r:id="rId1"/></sheets>' +
                '<definedNames><definedName name="_xlnm._FilterDatabase" localSheetId="0" hidden="1">' + rango + '</definedName></definedNames>' +
                '</workbook>'],
            ['xl/_rels/workbook.xml.rels',
                '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
                '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' +
                '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>' +
                '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>' +
                '</Relationships>'],
            ['xl/styles.xml',
                '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
                '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">' +
                '<numFmts count="2"><numFmt numFmtId="164" formatCode="dd/mm/yyyy"/><numFmt numFmtId="165" formatCode="dd/mm/yyyy\\ hh:mm"/></numFmts>' +
                '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>' +
                '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>' +
                '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>' +
                '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>' +
                '<cellXfs count="5">' +
                '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>' +
                '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>' +
                '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>' +
                '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>' +
                '<xf numFmtId="4" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>' +
                '</cellXfs>' +
                '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>' +
                '</styleSheet>'],
            ['xl/worksheets/sheet1.xml', hojaXml(encabezados, matriz)]
        ];
    }

    // ---------- ZIP sin compresión ----------

    var TABLA_CRC = (function () {
        var t = new Uint32Array(256);
        for (var n = 0; n < 256; n++) {
            var c = n;
            for (var k = 0; k < 8; k++) c = (c & 1) ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
            t[n] = c >>> 0;
        }
        return t;
    })();

    function crc32(bytes) {
        var c = 0xFFFFFFFF;
        for (var i = 0; i < bytes.length; i++) c = TABLA_CRC[(c ^ bytes[i]) & 0xFF] ^ (c >>> 8);
        return (c ^ 0xFFFFFFFF) >>> 0;
    }

    function crearZip(archivos) {
        var enc = new TextEncoder();
        var ahora = new Date();
        var dosHora = (ahora.getHours() << 11) | (ahora.getMinutes() << 5) | (ahora.getSeconds() >> 1);
        var dosFecha = ((Math.max(ahora.getFullYear(), 1980) - 1980) << 9) | ((ahora.getMonth() + 1) << 5) | ahora.getDate();

        var entradas = archivos.map(function (a) {
            var datos = enc.encode(a[1]);
            return { nombre: enc.encode(a[0]), datos: datos, crc: crc32(datos), offset: 0 };
        });

        var tam = 22;
        entradas.forEach(function (e) { tam += 30 + e.nombre.length + e.datos.length + 46 + e.nombre.length; });

        var buf = new Uint8Array(tam);
        var dv = new DataView(buf.buffer);
        var p = 0;
        function u16(v) { dv.setUint16(p, v, true); p += 2; }
        function u32(v) { dv.setUint32(p, v >>> 0, true); p += 4; }
        function bytes(b) { buf.set(b, p); p += b.length; }

        entradas.forEach(function (e) {
            e.offset = p;
            u32(0x04034b50); u16(20); u16(0x0800); u16(0); u16(dosHora); u16(dosFecha);
            u32(e.crc); u32(e.datos.length); u32(e.datos.length); u16(e.nombre.length); u16(0);
            bytes(e.nombre); bytes(e.datos);
        });
        var inicioDir = p;
        entradas.forEach(function (e) {
            u32(0x02014b50); u16(20); u16(20); u16(0x0800); u16(0); u16(dosHora); u16(dosFecha);
            u32(e.crc); u32(e.datos.length); u32(e.datos.length); u16(e.nombre.length);
            u16(0); u16(0); u16(0); u16(0); u32(0); u32(e.offset);
            bytes(e.nombre);
        });
        var tamDir = p - inicioDir;
        u32(0x06054b50); u16(0); u16(0); u16(entradas.length); u16(entradas.length); u32(tamDir); u32(inicioDir); u16(0);
        return buf;
    }

    // ---------- Tabla ----------

    function filaEncabezado(tabla) {
        if (tabla.tHead && tabla.tHead.rows.length) return tabla.tHead.rows[0];
        var f = tabla.rows[0];
        if (f && f.cells.length && Array.prototype.every.call(f.cells, function (c) { return c.tagName === 'TH'; })) return f;
        return null;
    }

    function filasDeDatos(tabla, nColumnas) {
        var res = [];
        Array.prototype.forEach.call(tabla.tBodies, function (tb) {
            Array.prototype.forEach.call(tb.rows, function (tr) {
                var mensaje = tr.cells.length === 1 && (tr.cells[0].colSpan > 1 || nColumnas > 1);
                if (!mensaje) res.push(tr);
            });
        });
        return res;
    }

    function nombreArchivo(nombre) {
        var base = String(nombre == null ? '' : nombre)
            .replace(/[\\\/:*?"<>|\u0000-\u001F]/g, '')
            .replace(/\s+/g, '_')
            .replace(/^[._]+|[._]+$/g, '');
        if (base.length > 80) base = base.slice(0, 80);
        if (!base) base = 'tabla';
        var d = new Date();
        function dos(n) { return (n < 10 ? '0' : '') + n; }
        return base + '_' + d.getFullYear() + dos(d.getMonth() + 1) + dos(d.getDate()) + '_' + dos(d.getHours()) + dos(d.getMinutes()) + '.xlsx';
    }

    function descargar(tabla, filas, nombre) {
        try {
            if (!tabla || typeof TextEncoder === 'undefined' || typeof Blob === 'undefined') return false;
            var cab = filaEncabezado(tabla);
            if (!cab) return false;

            var indices = [];
            var encabezados = [];
            Array.prototype.forEach.call(cab.cells, function (th, i) {
                var t = textoVisible(th);
                if (th.classList.contains('fara-col-accion') || !t || t.toLowerCase() === 'acciones') return;
                indices.push(i);
                encabezados.push(t);
            });
            if (!indices.length) return false;

            var lista = filas && filas.length !== undefined ? Array.prototype.slice.call(filas) : filasDeDatos(tabla, cab.cells.length);
            var matriz = lista.map(function (tr) {
                return indices.map(function (i) { return valorCelda(tr.cells[i]); });
            });

            var zip = crearZip(archivosXlsx(encabezados, matriz));
            var blob = new Blob([zip], { type: MIME });
            var url = URL.createObjectURL(blob);
            var a = document.createElement('a');
            a.href = url;
            a.download = nombreArchivo(nombre);
            a.style.display = 'none';
            document.body.appendChild(a);
            a.click();
            setTimeout(function () { URL.revokeObjectURL(url); a.remove(); }, 1000);
            return true;
        } catch (e) {
            if (window.console) console.error('FaraExcel: no se pudo generar el archivo', e);
            return false;
        }
    }

    window.FaraExcel = { descargar: descargar };
})();
