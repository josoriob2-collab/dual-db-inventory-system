-- ITEM 5 - Transacciones

CREATE OR REPLACE PROCEDURE registrar_pedido(p_cliente NUMBER, p_producto NUMBER, p_cantidad NUMBER) AS
    v_id NUMBER;
BEGIN
          INSERT INTO pedido(id_cliente) VALUES(p_cliente) RETURNING id_pedido INTO v_id;
          INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES(v_id, p_producto, p_cantidad);
    COMMIT;
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE;
END;

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT COUNT(*) FROM user_objects WHERE object_name IN ('TR_AUDITAR_PRODUCTO','TR_VALIDAR_DETALLE','TR_STOCK','TR_TOTAL','TR_PEDIDO_CERRADO','TR_PROTEGER_DETALLE','REGISTRAR_PEDIDO','CONTROL_TOTAL') AND status = 'VALID' AND object_type IN ('TRIGGER','PROCEDURE','PACKAGE','PACKAGE BODY')) = 9) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: objetos compilados');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: objetos compilados');
END;

-- A COMMIT - ANTES
SELECT 'A COMMIT - ANTES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS VARCHAR2(4000)), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS VARCHAR2(4000)), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS VARCHAR2(4000)), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS VARCHAR2(4000)), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS VARCHAR2(4000)), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS VARCHAR2(4000)), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS VARCHAR2(4000)), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

DECLARE
    v_pedido_id NUMBER;
BEGIN
    INSERT INTO pedido(id_cliente) VALUES (1)
    RETURNING id_pedido INTO v_pedido_id;
    DBMS_APPLICATION_INFO.SET_CLIENT_INFO(TO_CHAR(v_pedido_id));
END;

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO')), 1, 2);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO')), 2, 3);

COMMIT;

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT stock FROM producto WHERE id_producto = 1) = 18
        AND (SELECT stock FROM producto WHERE id_producto = 2) = 27
        AND (SELECT COUNT(*) FROM pedido WHERE total = 175000) = 1
        AND (SELECT COUNT(*) FROM movimiento_inventario) = 2
        AND (SELECT COUNT(*) FROM auditoria) = 5) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: COMMIT');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: COMMIT');
END;

-- A COMMIT - DESPUES
SELECT 'A COMMIT - DESPUES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS VARCHAR2(4000)), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS VARCHAR2(4000)), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS VARCHAR2(4000)), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS VARCHAR2(4000)), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS VARCHAR2(4000)), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS VARCHAR2(4000)), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS VARCHAR2(4000)), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

-- B ROLLBACK - ANTES
SELECT 'B ROLLBACK - ANTES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS VARCHAR2(4000)), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS VARCHAR2(4000)), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS VARCHAR2(4000)), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS VARCHAR2(4000)), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS VARCHAR2(4000)), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS VARCHAR2(4000)), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS VARCHAR2(4000)), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

DECLARE
    v_pedido_id NUMBER;
BEGIN
    INSERT INTO pedido(id_cliente) VALUES (1)
    RETURNING id_pedido INTO v_pedido_id;
    DBMS_APPLICATION_INFO.SET_CLIENT_INFO(TO_CHAR(v_pedido_id));
END;

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO')), 1, 1);

BEGIN
    INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO')), 3, 99);
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba un error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20001 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: ' || SQLERRM);
END;

ROLLBACK;

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT stock FROM producto WHERE id_producto = 1) = 18
        AND (SELECT stock FROM producto WHERE id_producto = 3) = 5
        AND (SELECT COUNT(*) FROM pedido) = 1
        AND (SELECT COUNT(*) FROM detalle_pedido) = 2
        AND (SELECT COUNT(*) FROM movimiento_inventario) = 2
        AND (SELECT COUNT(*) FROM auditoria) = 5) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: ROLLBACK');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: ROLLBACK');
END;

-- B ROLLBACK - DESPUES
SELECT 'B ROLLBACK - DESPUES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS VARCHAR2(4000)), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS VARCHAR2(4000)), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS VARCHAR2(4000)), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS VARCHAR2(4000)), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS VARCHAR2(4000)), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS VARCHAR2(4000)), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS VARCHAR2(4000)), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

-- C SAVEPOINT - ANTES
SELECT 'C SAVEPOINT - ANTES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS VARCHAR2(4000)), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS VARCHAR2(4000)), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS VARCHAR2(4000)), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS VARCHAR2(4000)), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS VARCHAR2(4000)), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS VARCHAR2(4000)), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS VARCHAR2(4000)), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

DECLARE
    v_pedido_id NUMBER;
BEGIN
    INSERT INTO pedido(id_cliente) VALUES (1)
    RETURNING id_pedido INTO v_pedido_id;
    DBMS_APPLICATION_INFO.SET_CLIENT_INFO(TO_CHAR(v_pedido_id));
END;

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO')), 2, 1);

SAVEPOINT linea;

BEGIN
    INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO')), 3, 99);
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba un error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20001 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: ' || SQLERRM);
END;

ROLLBACK TO SAVEPOINT linea;

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO')), 3, 1);

COMMIT;

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT stock FROM producto WHERE id_producto = 2) = 26
        AND (SELECT stock FROM producto WHERE id_producto = 3) = 4
        AND (SELECT COUNT(*) FROM pedido WHERE total = 625000) = 1
        AND (SELECT COUNT(*) FROM pedido) = 2
        AND (SELECT COUNT(*) FROM movimiento_inventario) = 4
        AND (SELECT COUNT(*) FROM auditoria) = 7) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: SAVEPOINT');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: SAVEPOINT');
END;

-- C SAVEPOINT - DESPUES
SELECT 'C SAVEPOINT - DESPUES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS VARCHAR2(4000)), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS VARCHAR2(4000)), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS VARCHAR2(4000)), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS VARCHAR2(4000)), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS VARCHAR2(4000)), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS VARCHAR2(4000)), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS VARCHAR2(4000)), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

-- D VALIDO - ANTES
SELECT 'D VALIDO - ANTES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS VARCHAR2(4000)), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS VARCHAR2(4000)), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS VARCHAR2(4000)), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS VARCHAR2(4000)), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS VARCHAR2(4000)), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS VARCHAR2(4000)), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS VARCHAR2(4000)), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

BEGIN registrar_pedido(2, 1, 1); END;

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT stock FROM producto WHERE id_producto = 1) = 17
        AND (SELECT COUNT(*) FROM pedido) = 3
        AND (SELECT COUNT(*) FROM pedido WHERE total = 50000) = 1
        AND (SELECT COUNT(*) FROM movimiento_inventario) = 5
        AND (SELECT COUNT(*) FROM auditoria) = 8) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: procedimiento valido');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: procedimiento valido');
END;

-- D VALIDO - DESPUES
SELECT 'D VALIDO - DESPUES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS VARCHAR2(4000)), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS VARCHAR2(4000)), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS VARCHAR2(4000)), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS VARCHAR2(4000)), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS VARCHAR2(4000)), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS VARCHAR2(4000)), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS VARCHAR2(4000)), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

-- D INVALIDO - ANTES
SELECT 'D INVALIDO - ANTES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS VARCHAR2(4000)), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS VARCHAR2(4000)), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS VARCHAR2(4000)), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS VARCHAR2(4000)), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS VARCHAR2(4000)), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS VARCHAR2(4000)), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS VARCHAR2(4000)), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

BEGIN
    registrar_pedido(2, 1, 999);
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba un error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20001 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: ' || SQLERRM);
END;

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT stock FROM producto WHERE id_producto = 1) = 17
        AND (SELECT COUNT(*) FROM pedido) = 3
        AND (SELECT COUNT(*) FROM detalle_pedido) = 5
        AND (SELECT COUNT(*) FROM movimiento_inventario) = 5
        AND (SELECT COUNT(*) FROM auditoria) = 8) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: procedimiento invalido');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: procedimiento invalido');
END;

-- D INVALIDO - DESPUES
SELECT 'D INVALIDO - DESPUES' AS etapa, tabla, id_registro, datos
FROM (
    SELECT 1 AS orden, 'producto' AS tabla, t.id_producto AS id_registro,
           'nombre=' || COALESCE(CAST(t.nombre AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio=' || COALESCE(CAST(t.precio AS VARCHAR2(4000)), 'NULL') || '; ' || 'stock=' || COALESCE(CAST(t.stock AS VARCHAR2(4000)), 'NULL') AS datos
    FROM producto t
    UNION ALL
    SELECT 1, 'producto', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM producto)
    UNION ALL
    SELECT 2 AS orden, 'pedido' AS tabla, t.id_pedido AS id_registro,
           'id_cliente=' || COALESCE(CAST(t.id_cliente AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') || '; ' || 'estado=' || COALESCE(CAST(t.estado AS VARCHAR2(4000)), 'NULL') || '; ' || 'total=' || COALESCE(CAST(t.total AS VARCHAR2(4000)), 'NULL') AS datos
    FROM pedido t
    UNION ALL
    SELECT 2, 'pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM pedido)
    UNION ALL
    SELECT 3 AS orden, 'detalle_pedido' AS tabla, t.id_detalle AS id_registro,
           'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'precio_unitario=' || COALESCE(CAST(t.precio_unitario AS VARCHAR2(4000)), 'NULL') AS datos
    FROM detalle_pedido t
    UNION ALL
    SELECT 3, 'detalle_pedido', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM detalle_pedido)
    UNION ALL
    SELECT 4 AS orden, 'movimiento_inventario' AS tabla, t.id_mov AS id_registro,
           'id_producto=' || COALESCE(CAST(t.id_producto AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_pedido=' || COALESCE(CAST(t.id_pedido AS VARCHAR2(4000)), 'NULL') || '; ' || 'tipo=' || COALESCE(CAST(t.tipo AS VARCHAR2(4000)), 'NULL') || '; ' || 'cantidad=' || COALESCE(CAST(t.cantidad AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM movimiento_inventario t
    UNION ALL
    SELECT 4, 'movimiento_inventario', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM movimiento_inventario)
    UNION ALL
    SELECT 5 AS orden, 'auditoria' AS tabla, t.id_aud AS id_registro,
           'tabla=' || COALESCE(CAST(t.tabla AS VARCHAR2(4000)), 'NULL') || '; ' || 'operacion=' || COALESCE(CAST(t.operacion AS VARCHAR2(4000)), 'NULL') || '; ' || 'id_registro=' || COALESCE(CAST(t.id_registro AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_anterior=' || COALESCE(CAST(t.dato_anterior AS VARCHAR2(4000)), 'NULL') || '; ' || 'dato_nuevo=' || COALESCE(CAST(t.dato_nuevo AS VARCHAR2(4000)), 'NULL') || '; ' || 'usuario=' || COALESCE(CAST(t.usuario AS VARCHAR2(4000)), 'NULL') || '; ' || 'fecha=' || COALESCE(TO_CHAR(t.fecha, 'YYYY-MM-DD HH24:MI:SS.FF3'), 'NULL') AS datos
    FROM auditoria t
    UNION ALL
    SELECT 5, 'auditoria', CAST(NULL AS NUMBER), '(sin registros)' FROM dual
    WHERE NOT EXISTS (SELECT 1 FROM auditoria)
) estado
ORDER BY orden, id_registro;

-- FIN: pruebas del script completadas sin fallos de asercion

-- Limpiar el identificador de prueba de esta sesion.
BEGIN
    DBMS_APPLICATION_INFO.SET_CLIENT_INFO(NULL);
END;
