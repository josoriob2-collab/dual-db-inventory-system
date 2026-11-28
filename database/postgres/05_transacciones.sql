SET standard_conforming_strings = on;
SET search_path TO public;

SELECT 'ITEM 5 - Transacciones' AS etapa;

CREATE OR REPLACE PROCEDURE registrar_pedido(p_cliente integer, p_producto integer, p_cantidad integer) LANGUAGE plpgsql AS '
DECLARE
    v_id integer;
    fallo text;
    codigo text;
BEGIN
    BEGIN
        INSERT INTO pedido(id_cliente) VALUES(p_cliente) RETURNING id_pedido INTO v_id;
        INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES(v_id, p_producto, p_cantidad);
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS fallo = MESSAGE_TEXT, codigo = RETURNED_SQLSTATE;
    END;
    IF fallo IS NOT NULL THEN
        -- El bloque EXCEPTION ya deshizo las inserciones fallidas.
        RAISE EXCEPTION ''%'', fallo USING ERRCODE = codigo;
    END IF;
    COMMIT;
END;
';

-- A COMMIT - ANTES
SELECT 'A COMMIT - ANTES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS text), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS text), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS text), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS text), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS text), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS text), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS text), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS text), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS text), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS text), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS text), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

BEGIN;

INSERT INTO pedido(id_cliente) VALUES (1);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (currval(pg_get_serial_sequence('pedido', 'id_pedido')), 1, 2);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (currval(pg_get_serial_sequence('pedido', 'id_pedido')), 2, 3);

COMMIT;

DO '
BEGIN
    IF NOT ((SELECT stock FROM producto WHERE id_producto = 1) = 18
        AND (SELECT stock FROM producto WHERE id_producto = 2) = 27
        AND (SELECT COUNT(*) FROM pedido WHERE total = 175000) = 1
        AND (SELECT COUNT(*) FROM movimiento_inventario) = 2
        AND (SELECT COUNT(*) FROM auditoria) = 5) THEN
        RAISE EXCEPTION ''FALLO: COMMIT'';
    END IF;
    RAISE NOTICE ''OK: COMMIT'';
END;
';

-- A COMMIT - DESPUES
SELECT 'A COMMIT - DESPUES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS text), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS text), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS text), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS text), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS text), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS text), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS text), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS text), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS text), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS text), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS text), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

-- B ROLLBACK - ANTES
SELECT 'B ROLLBACK - ANTES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS text), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS text), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS text), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS text), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS text), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS text), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS text), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS text), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS text), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS text), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS text), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

BEGIN;

INSERT INTO pedido(id_cliente) VALUES (1);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (currval(pg_get_serial_sequence('pedido', 'id_pedido')), 1, 1);

DO '
BEGIN
    BEGIN
        INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (currval(pg_get_serial_sequence(''pedido'', ''id_pedido'')), 3, 99);
        RAISE EXCEPTION ''FALLO: se esperaba error de negocio'';
    EXCEPTION WHEN SQLSTATE ''P2001'' THEN
        RAISE NOTICE ''OK: error de negocio esperado (P2001)'';
    END;
END;
';
ROLLBACK;


DO '
BEGIN
    IF NOT ((SELECT stock FROM producto WHERE id_producto = 1) = 18
        AND (SELECT stock FROM producto WHERE id_producto = 3) = 5
        AND (SELECT COUNT(*) FROM pedido) = 1
        AND (SELECT COUNT(*) FROM detalle_pedido) = 2
        AND (SELECT COUNT(*) FROM movimiento_inventario) = 2
        AND (SELECT COUNT(*) FROM auditoria) = 5) THEN
        RAISE EXCEPTION ''FALLO: ROLLBACK'';
    END IF;
    RAISE NOTICE ''OK: ROLLBACK'';
END;
';

-- B ROLLBACK - DESPUES
SELECT 'B ROLLBACK - DESPUES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS text), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS text), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS text), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS text), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS text), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS text), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS text), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS text), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS text), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS text), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS text), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

-- C SAVEPOINT - ANTES
SELECT 'C SAVEPOINT - ANTES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS text), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS text), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS text), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS text), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS text), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS text), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS text), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS text), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS text), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS text), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS text), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

BEGIN;

INSERT INTO pedido(id_cliente) VALUES (1);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (currval(pg_get_serial_sequence('pedido', 'id_pedido')), 2, 1);

SAVEPOINT linea;

DO '
BEGIN
    BEGIN
        INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (currval(pg_get_serial_sequence(''pedido'', ''id_pedido'')), 3, 99);
        RAISE EXCEPTION ''FALLO: se esperaba error de negocio'';
    EXCEPTION WHEN SQLSTATE ''P2001'' THEN
        RAISE NOTICE ''OK: error de negocio esperado (P2001)'';
    END;
END;
';
ROLLBACK TO SAVEPOINT linea;

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (currval(pg_get_serial_sequence('pedido', 'id_pedido')), 3, 1);

COMMIT;

DO '
BEGIN
    IF NOT ((SELECT stock FROM producto WHERE id_producto = 2) = 26
        AND (SELECT stock FROM producto WHERE id_producto = 3) = 4
        AND (SELECT COUNT(*) FROM pedido WHERE total = 625000) = 1
        AND (SELECT COUNT(*) FROM pedido) = 2
        AND (SELECT COUNT(*) FROM movimiento_inventario) = 4
        AND (SELECT COUNT(*) FROM auditoria) = 7) THEN
        RAISE EXCEPTION ''FALLO: SAVEPOINT'';
    END IF;
    RAISE NOTICE ''OK: SAVEPOINT'';
END;
';

-- C SAVEPOINT - DESPUES
SELECT 'C SAVEPOINT - DESPUES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS text), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS text), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS text), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS text), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS text), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS text), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS text), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS text), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS text), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS text), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS text), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

-- D VALIDO - ANTES
SELECT 'D VALIDO - ANTES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS text), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS text), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS text), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS text), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS text), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS text), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS text), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS text), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS text), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS text), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS text), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

CALL registrar_pedido(2, 1, 1);

DO '
BEGIN
    IF NOT ((SELECT stock FROM producto WHERE id_producto = 1) = 17
        AND (SELECT COUNT(*) FROM pedido) = 3
        AND (SELECT COUNT(*) FROM pedido WHERE total = 50000) = 1
        AND (SELECT COUNT(*) FROM movimiento_inventario) = 5
        AND (SELECT COUNT(*) FROM auditoria) = 8) THEN
        RAISE EXCEPTION ''FALLO: procedimiento valido'';
    END IF;
    RAISE NOTICE ''OK: procedimiento valido'';
END;
';

-- D VALIDO - DESPUES
SELECT 'D VALIDO - DESPUES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS text), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS text), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS text), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS text), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS text), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS text), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS text), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS text), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS text), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS text), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS text), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

-- D INVALIDO - ANTES
SELECT 'D INVALIDO - ANTES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS text), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS text), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS text), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS text), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS text), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS text), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS text), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS text), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS text), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS text), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS text), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

DO '
BEGIN
    BEGIN
        CALL registrar_pedido(2, 1, 999);
        RAISE EXCEPTION ''FALLO: se esperaba error de negocio'';
    EXCEPTION WHEN SQLSTATE ''P2001'' THEN
        RAISE NOTICE ''OK: error de negocio esperado (P2001)'';
    END;
END;
';


DO '
BEGIN
    IF NOT ((SELECT stock FROM producto WHERE id_producto = 1) = 17
        AND (SELECT COUNT(*) FROM pedido) = 3
        AND (SELECT COUNT(*) FROM detalle_pedido) = 5
        AND (SELECT COUNT(*) FROM movimiento_inventario) = 5
        AND (SELECT COUNT(*) FROM auditoria) = 8) THEN
        RAISE EXCEPTION ''FALLO: procedimiento invalido'';
    END IF;
    RAISE NOTICE ''OK: procedimiento invalido'';
END;
';

-- D INVALIDO - DESPUES
SELECT 'D INVALIDO - DESPUES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS text), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS text), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS text), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS text), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS text), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS text), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS text), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS text), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS text), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS text), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS text), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS text), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS text), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS text), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS text), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.MS'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS integer), '(sin registros)'
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

SELECT 'FIN: pruebas del script completadas sin fallos de asercion' AS etapa;
