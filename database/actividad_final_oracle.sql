-- Ejecutar como TIENDA en una PDB, con confirmacion manual.
-- Recrea las tablas del proyecto. Usar un entorno exclusivo de pruebas.
-- / delimita bloques PL/SQL en modo script.
BEGIN
    IF USER <> 'TIENDA' OR SYS_CONTEXT('USERENV','CON_NAME') = 'CDB$ROOT' THEN
        RAISE_APPLICATION_ERROR(-20996, 'Conecte al esquema TIENDA en una PDB');
    END IF;
END;
/

SELECT 'ITEM 1 - Modelo' AS etapa FROM dual;

BEGIN
    FOR t IN (SELECT table_name FROM user_tables WHERE table_name IN ('MOVIMIENTO_INVENTARIO','DETALLE_PEDIDO','PEDIDO','AUDITORIA','PRODUCTO','CLIENTE')) LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
    END LOOP;
END;
/

CREATE TABLE cliente (
    id_cliente NUMBER(9) GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre VARCHAR2(100) NOT NULL,
    email VARCHAR2(120) NOT NULL UNIQUE
);
CREATE TABLE producto (
    id_producto NUMBER(9) GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre VARCHAR2(100) NOT NULL,
    precio NUMBER(12, 2) NOT NULL CHECK (precio > 0),
    stock NUMBER(9) DEFAULT 0 NOT NULL CHECK (stock >= 0)
);
CREATE TABLE pedido (
    id_pedido NUMBER(9) GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_cliente NUMBER(9) NOT NULL REFERENCES cliente(id_cliente),
    fecha TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    estado VARCHAR2(15) DEFAULT 'ABIERTO' NOT NULL CHECK (estado IN ('ABIERTO','ENTREGADO','CANCELADO')),
    total NUMBER(14, 2) DEFAULT 0 NOT NULL CHECK (total >= 0)
);
CREATE TABLE detalle_pedido (
    id_detalle NUMBER(9) GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_pedido NUMBER(9) NOT NULL REFERENCES pedido(id_pedido) ON DELETE CASCADE,
    id_producto NUMBER(9) NOT NULL REFERENCES producto(id_producto),
    cantidad NUMBER(9) NOT NULL CHECK (cantidad > 0),
    precio_unitario NUMBER(12, 2) DEFAULT 0 NOT NULL CHECK (precio_unitario >= 0)
);
CREATE TABLE movimiento_inventario (
    id_mov NUMBER(9) GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_producto NUMBER(9) NOT NULL REFERENCES producto(id_producto),
    id_pedido NUMBER(9) REFERENCES pedido(id_pedido) ON DELETE SET NULL,
    tipo VARCHAR2(10) NOT NULL CHECK (tipo IN ('SALIDA','ENTRADA')),
    cantidad NUMBER(9) NOT NULL CHECK (cantidad > 0),
    fecha TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);
CREATE TABLE auditoria (
    id_aud NUMBER(9) GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tabla VARCHAR2(50) NOT NULL,
    operacion VARCHAR2(10) NOT NULL,
    id_registro NUMBER(9),
    dato_anterior VARCHAR2(400),
    dato_nuevo VARCHAR2(400),
    usuario VARCHAR2(128) DEFAULT USER NOT NULL,
    fecha TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);
CREATE INDEX ix_pedido_cliente ON pedido(id_cliente);
CREATE INDEX ix_detalle_pedido ON detalle_pedido(id_pedido);
CREATE INDEX ix_detalle_prod ON detalle_pedido(id_producto);
CREATE INDEX ix_mov_producto ON movimiento_inventario(id_producto);
CREATE INDEX ix_mov_pedido ON movimiento_inventario(id_pedido);
INSERT INTO cliente(nombre, email) VALUES (UNISTR('Juan Rodr\00EDguez'),'juan@correo.com');
INSERT INTO cliente(nombre, email) VALUES (UNISTR('Luis G\00F3mez'),'luis@correo.com');
INSERT INTO producto(nombre, precio, stock) VALUES ('Teclado', 50000, 20);
INSERT INTO producto(nombre, precio, stock) VALUES ('Mouse', 25000, 30);
INSERT INTO producto(nombre, precio, stock) VALUES ('Monitor', 600000, 5);
COMMIT;

SELECT table_name FROM user_tables WHERE table_name IN ('MOVIMIENTO_INVENTARIO','DETALLE_PEDIDO','PEDIDO','AUDITORIA','PRODUCTO','CLIENTE');

SELECT * FROM cliente;
SELECT * FROM producto;

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT COUNT(*) FROM cliente) = 2
        AND (SELECT COUNT(*) FROM cliente WHERE id_cliente = 1 AND nombre = UNISTR('Juan Rodr\00EDguez')) = 1
        AND (SELECT COUNT(*) FROM cliente WHERE id_cliente = 2 AND nombre = UNISTR('Luis G\00F3mez')) = 1
        AND (SELECT COUNT(*) FROM producto) = 3) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: datos iniciales');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: datos iniciales');
END;
/

SELECT 'ITEM 2 - Auditoria' AS etapa FROM dual;

CREATE OR REPLACE TRIGGER tr_auditar_producto AFTER INSERT OR UPDATE OR DELETE ON producto FOR EACH ROW
DECLARE
    anterior VARCHAR2(400);
    nuevo VARCHAR2(400);
    registro NUMBER;
    op VARCHAR2(10);
BEGIN
    IF UPDATING AND :OLD.precio = :NEW.precio AND :OLD.stock = :NEW.stock THEN
           RETURN;
    END IF;
    IF NOT INSERTING THEN
        anterior := 'precio='||:OLD.precio||', stock='||:OLD.stock; registro := :OLD.id_producto;
    END IF;
    IF NOT DELETING THEN
        nuevo := 'precio='||:NEW.precio||', stock='||:NEW.stock; registro := :NEW.id_producto;
    END IF;
    IF INSERTING THEN
        op := 'INSERT'; ELSIF UPDATING THEN op := 'UPDATE'; ELSE op := 'DELETE';
    END IF;
    INSERT INTO auditoria(tabla, operacion, id_registro, dato_anterior, dato_nuevo) VALUES ('producto', op, registro, anterior, nuevo);
END;
/

INSERT INTO producto(nombre, precio, stock) VALUES ('Temporal', 1000, 10);
SELECT * FROM auditoria ORDER BY id_aud;
UPDATE producto SET precio = 1200 WHERE nombre = 'Temporal';
SELECT * FROM auditoria ORDER BY id_aud;
UPDATE producto SET nombre = 'Temporal renombrado' WHERE nombre = 'Temporal';
SELECT COUNT(*) AS auditorias_esperadas_2 FROM auditoria;
DELETE FROM producto WHERE nombre = 'Temporal renombrado';
COMMIT;
SELECT * FROM auditoria ORDER BY id_aud;

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT COUNT(*) FROM auditoria) = 3
        AND (SELECT COUNT(*) FROM auditoria WHERE operacion = 'INSERT' AND dato_anterior IS NULL AND dato_nuevo LIKE '%1000%') = 1
        AND (SELECT COUNT(*) FROM auditoria WHERE operacion = 'UPDATE' AND dato_anterior LIKE '%1000%' AND dato_nuevo LIKE '%1200%') = 1
        AND (SELECT COUNT(*) FROM auditoria WHERE operacion = 'DELETE' AND dato_nuevo IS NULL) = 1) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: auditoria completa');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: auditoria completa');
END;
/

SELECT 'ITEM 3 - Detalle' AS etapa FROM dual;

CREATE OR REPLACE TRIGGER tr_validar_detalle BEFORE INSERT ON detalle_pedido FOR EACH ROW
DECLARE
    disponible NUMBER;
    vigente NUMBER;
    estado_actual VARCHAR2(15);
BEGIN
    SELECT estado INTO estado_actual FROM pedido WHERE id_pedido = :NEW.id_pedido FOR UPDATE;
    IF estado_actual <> 'ABIERTO' THEN
        RAISE_APPLICATION_ERROR(-20002,'Pedido cerrado');
    END IF;
    SELECT stock, precio INTO disponible, vigente FROM producto WHERE id_producto = :NEW.id_producto FOR UPDATE;
    IF disponible < :NEW.cantidad THEN
        RAISE_APPLICATION_ERROR(-20001,'Stock insuficiente producto '||:NEW.id_producto||' (disponible '||disponible||', pedido '||:NEW.cantidad||')');
    END IF;
    :NEW.precio_unitario := vigente;
END;
/
CREATE OR REPLACE TRIGGER tr_stock AFTER INSERT ON detalle_pedido FOR EACH ROW
BEGIN
    UPDATE producto SET stock = stock-:NEW.cantidad WHERE id_producto = :NEW.id_producto;
    INSERT INTO movimiento_inventario(id_producto, id_pedido, tipo, cantidad) VALUES (:NEW.id_producto, :NEW.id_pedido,'SALIDA', :NEW.cantidad);
END;
/

INSERT INTO pedido(id_cliente) VALUES (1);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES ((SELECT MAX(id_pedido) FROM pedido), 1, 2);

SELECT * FROM producto ORDER BY id_producto;
SELECT * FROM pedido ORDER BY id_pedido;
SELECT * FROM detalle_pedido ORDER BY id_detalle;
SELECT * FROM movimiento_inventario ORDER BY id_mov;
SELECT * FROM auditoria ORDER BY id_aud;

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad, precio_unitario) VALUES ((SELECT MAX(id_pedido) FROM pedido), 2, 1, 1);

SELECT * FROM detalle_pedido ORDER BY id_detalle;

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT stock FROM producto WHERE id_producto = 1) = 18
        AND (SELECT COUNT(*) FROM detalle_pedido WHERE id_producto = 1 AND precio_unitario = 50000 AND cantidad = 2) = 1
        AND (SELECT COUNT(*) FROM detalle_pedido WHERE id_producto = 2 AND precio_unitario = 25000) = 1
        AND (SELECT COUNT(*) FROM movimiento_inventario WHERE tipo = 'SALIDA') = 2
        AND (SELECT COUNT(*) FROM auditoria) = 5) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: precio impuesto y stock descontado');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: precio impuesto y stock descontado');
END;
/

SAVEPOINT prueba_error;

BEGIN
    INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES ((SELECT MAX(id_pedido) FROM pedido), 3, 99);
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba un error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20001 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: ' || SQLERRM);
END;
/

ROLLBACK TO SAVEPOINT prueba_error;
ROLLBACK;

SELECT 'ITEM 4 - Total y pedido cerrado' AS etapa FROM dual;

-- Estado privado por sesión; se restablece incluso ante errores.
CREATE OR REPLACE PACKAGE control_total AS
    FUNCTION ajuste_activo RETURN BOOLEAN;
    PROCEDURE ajustar(p_id NUMBER, p_delta NUMBER);
END control_total;
/
CREATE OR REPLACE PACKAGE BODY control_total AS
    ajustando BOOLEAN := FALSE;
    FUNCTION ajuste_activo RETURN BOOLEAN IS
    BEGIN
           RETURN ajustando;
    END;
    PROCEDURE ajustar(p_id NUMBER, p_delta NUMBER) IS
    BEGIN
        ajustando := TRUE;
        UPDATE pedido SET total = total + p_delta WHERE id_pedido = p_id;
        ajustando := FALSE;
    EXCEPTION
        WHEN OTHERS THEN
            ajustando := FALSE;
               RAISE;
    END;
END control_total;
/

CREATE OR REPLACE TRIGGER tr_total AFTER INSERT OR DELETE ON detalle_pedido FOR EACH ROW
BEGIN
    IF INSERTING THEN
        control_total.ajustar(:NEW.id_pedido, :NEW.cantidad * :NEW.precio_unitario);
    ELSE
        control_total.ajustar(:OLD.id_pedido, -:OLD.cantidad * :OLD.precio_unitario);
    END IF;
END;
/
CREATE OR REPLACE TRIGGER tr_pedido_cerrado BEFORE INSERT OR UPDATE OR DELETE ON pedido FOR EACH ROW
BEGIN
    IF INSERTING THEN
        IF :NEW.total <> 0 OR :NEW.estado <> 'ABIERTO' THEN
            RAISE_APPLICATION_ERROR(-20004, 'Pedido nuevo debe iniciar abierto y en cero');
        END IF;
        RETURN;
    END IF;
    IF UPDATING AND :NEW.total <> :OLD.total AND NOT control_total.ajuste_activo THEN
     RAISE_APPLICATION_ERROR(-20004, 'El total es automatico');
    END IF;
    IF :OLD.estado <> 'ABIERTO' THEN
        RAISE_APPLICATION_ERROR(-20002,'Pedido cerrado');
    END IF;
    IF DELETING THEN
        RAISE_APPLICATION_ERROR(-20003,'No se elimina la cabecera');
    END IF;
END;
/
CREATE OR REPLACE TRIGGER tr_proteger_detalle BEFORE UPDATE OR DELETE ON detalle_pedido FOR EACH ROW
DECLARE
    e VARCHAR2(15);
BEGIN
    IF UPDATING THEN
        RAISE_APPLICATION_ERROR(-20003,'Detalle inmutable: elimine y vuelva a insertar');
    END IF;
    SELECT estado INTO e FROM pedido WHERE id_pedido = :OLD.id_pedido FOR UPDATE;
    IF e <> 'ABIERTO' THEN
        RAISE_APPLICATION_ERROR(-20002,'Pedido cerrado');
    END IF;
    UPDATE producto SET stock = stock+:OLD.cantidad WHERE id_producto = :OLD.id_producto;
    INSERT INTO movimiento_inventario(id_producto, id_pedido, tipo, cantidad) VALUES(:OLD.id_producto, :OLD.id_pedido,'ENTRADA', :OLD.cantidad);
END;
/

INSERT INTO pedido(id_cliente) VALUES (1);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES ((SELECT MAX(id_pedido) FROM pedido), 1, 2);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES ((SELECT MAX(id_pedido) FROM pedido), 2, 3);

SELECT * FROM pedido;

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT COUNT(*) FROM pedido WHERE total = 175000) = 1) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: total de dos lineas');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: total de dos lineas');
END;
/

DELETE FROM detalle_pedido WHERE id_pedido = (SELECT MAX(id_pedido) FROM pedido) AND id_producto = 2;
DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT COUNT(*) FROM pedido WHERE total = 100000) = 1
        AND (SELECT stock FROM producto WHERE id_producto = 2) = 30) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: total y devolucion al eliminar');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: total y devolucion al eliminar');
END;
/

SELECT * FROM pedido;
BEGIN
    UPDATE pedido SET total = 1 WHERE id_pedido = (SELECT MAX(id_pedido) FROM pedido);
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba rechazo del total');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20004 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: total manual rechazado');
END;
/

UPDATE pedido SET estado = 'ENTREGADO' WHERE id_pedido = (SELECT MAX(id_pedido) FROM pedido);
SAVEPOINT cerrado;

BEGIN
    UPDATE pedido SET estado = 'CANCELADO' WHERE id_pedido = (SELECT MAX(id_pedido) FROM pedido);
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba un error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20002 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: ' || SQLERRM);
END;
/

ROLLBACK TO SAVEPOINT cerrado;

BEGIN
    INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad)
    VALUES ((SELECT MAX(id_pedido) FROM pedido), 1, 1);
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba rechazo de pedido cerrado');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20002 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: insertar detalle en pedido cerrado rechazado');
END;
/
BEGIN
    DELETE FROM detalle_pedido WHERE id_pedido = (SELECT MAX(id_pedido) FROM pedido);
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba rechazo de borrado');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20002 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: eliminar detalle de pedido cerrado rechazado');
END;
/

ROLLBACK;

SELECT 'ITEM 5 - Transacciones' AS etapa FROM dual;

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
/

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT COUNT(*) FROM user_objects WHERE object_name IN ('TR_AUDITAR_PRODUCTO','TR_VALIDAR_DETALLE','TR_STOCK','TR_TOTAL','TR_PEDIDO_CERRADO','TR_PROTEGER_DETALLE','REGISTRAR_PEDIDO','CONTROL_TOTAL') AND status <> 'VALID') = 0) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: objetos compilados');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: objetos compilados');
END;
/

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

INSERT INTO pedido(id_cliente) VALUES (1);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES ((SELECT MAX(id_pedido) FROM pedido), 1, 2);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES ((SELECT MAX(id_pedido) FROM pedido), 2, 3);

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
/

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

INSERT INTO pedido(id_cliente) VALUES (1);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES ((SELECT MAX(id_pedido) FROM pedido), 1, 1);

BEGIN
    INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES ((SELECT MAX(id_pedido) FROM pedido), 3, 99);
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba un error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20001 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: ' || SQLERRM);
END;
/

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
/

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

INSERT INTO pedido(id_cliente) VALUES (1);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES ((SELECT MAX(id_pedido) FROM pedido), 2, 1);

SAVEPOINT linea;

BEGIN
    INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES ((SELECT MAX(id_pedido) FROM pedido), 3, 99);
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba un error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20001 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: ' || SQLERRM);
END;
/

ROLLBACK TO SAVEPOINT linea;

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES ((SELECT MAX(id_pedido) FROM pedido), 3, 1);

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
/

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
/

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
/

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
/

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
/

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

SELECT 'FIN: pruebas del script completadas sin fallos de asercion' AS etapa FROM dual;

COMMIT;
