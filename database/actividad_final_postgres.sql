SET standard_conforming_strings = on;

-- Ejecutar en tienda.public, con autocommit y sin transaccion externa.
-- Recrea las tablas del proyecto. Usar un entorno exclusivo de pruebas.
DO '
BEGIN
    IF current_database() <> ''tienda'' THEN
        RAISE EXCEPTION ''Conecte a la base de pruebas tienda'';
    END IF;
END;
';
SET search_path TO public;

SELECT 'ITEM 1 - Modelo' AS etapa;

BEGIN;
DROP TABLE IF EXISTS movimiento_inventario, detalle_pedido, pedido, auditoria, producto, cliente;
DROP PROCEDURE IF EXISTS registrar_pedido(integer, integer, integer);

CREATE TABLE cliente (
    id_cliente INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    email VARCHAR(120) NOT NULL UNIQUE
);
CREATE TABLE producto (
    id_producto INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    precio NUMERIC(12, 2) NOT NULL CHECK (precio > 0),
    stock INTEGER DEFAULT 0 NOT NULL CHECK (stock BETWEEN 0 AND 999999999)
);
CREATE TABLE pedido (
    id_pedido INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_cliente INTEGER NOT NULL REFERENCES cliente(id_cliente),
    fecha TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
    estado VARCHAR(15) DEFAULT 'ABIERTO' NOT NULL CHECK (estado IN ('ABIERTO','ENTREGADO','CANCELADO')),
    total NUMERIC(14, 2) DEFAULT 0 NOT NULL CHECK (total >= 0)
);
CREATE TABLE detalle_pedido (
    id_detalle INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_pedido INTEGER NOT NULL REFERENCES pedido(id_pedido) ON DELETE CASCADE,
    id_producto INTEGER NOT NULL REFERENCES producto(id_producto),
    cantidad INTEGER NOT NULL CHECK (cantidad BETWEEN 1 AND 999999999),
    precio_unitario NUMERIC(12, 2) DEFAULT 0 NOT NULL CHECK (precio_unitario >= 0)
);
CREATE TABLE movimiento_inventario (
    id_mov INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_producto INTEGER NOT NULL REFERENCES producto(id_producto),
    id_pedido INTEGER REFERENCES pedido(id_pedido) ON DELETE SET NULL,
    tipo VARCHAR(10) NOT NULL CHECK (tipo IN ('SALIDA','ENTRADA')),
    cantidad INTEGER NOT NULL CHECK (cantidad BETWEEN 1 AND 999999999),
    fecha TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);
CREATE TABLE auditoria (
    id_aud INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tabla VARCHAR(50) NOT NULL,
    operacion VARCHAR(10) NOT NULL,
    id_registro INTEGER,
    dato_anterior VARCHAR(400),
    dato_nuevo VARCHAR(400),
    usuario VARCHAR(128) DEFAULT CURRENT_USER NOT NULL,
    fecha TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);
CREATE INDEX ix_pedido_cliente ON pedido(id_cliente);
CREATE INDEX ix_detalle_pedido ON detalle_pedido(id_pedido);
CREATE INDEX ix_detalle_prod ON detalle_pedido(id_producto);
CREATE INDEX ix_mov_producto ON movimiento_inventario(id_producto);
CREATE INDEX ix_mov_pedido ON movimiento_inventario(id_pedido);
INSERT INTO cliente(nombre, email) VALUES (U&'Juan Rodr\00EDguez','juan@correo.com');
INSERT INTO cliente(nombre, email) VALUES (U&'Luis G\00F3mez','luis@correo.com');
INSERT INTO producto(nombre, precio, stock) VALUES ('Teclado', 50000, 20);
INSERT INTO producto(nombre, precio, stock) VALUES ('Mouse', 25000, 30);
INSERT INTO producto(nombre, precio, stock) VALUES ('Monitor', 600000, 5);
COMMIT;

SELECT table_name FROM information_schema.tables WHERE table_schema = current_schema() AND table_name IN ('movimiento_inventario','detalle_pedido','pedido','auditoria','producto','cliente');

SELECT * FROM cliente;
SELECT * FROM producto;

DO '
BEGIN
    IF NOT ((SELECT COUNT(*) FROM cliente) = 2
        AND (SELECT COUNT(*) FROM cliente WHERE id_cliente = 1 AND nombre = U&''Juan Rodr\00EDguez'') = 1
        AND (SELECT COUNT(*) FROM cliente WHERE id_cliente = 2 AND nombre = U&''Luis G\00F3mez'') = 1
        AND (SELECT COUNT(*) FROM producto) = 3) THEN
        RAISE EXCEPTION ''FALLO: datos iniciales'';
    END IF;
    RAISE NOTICE ''OK: datos iniciales'';
END;
';

SELECT 'ITEM 2 - Auditoria' AS etapa;

CREATE OR REPLACE FUNCTION auditar_producto() RETURNS trigger LANGUAGE plpgsql AS '
DECLARE
    anterior text;
    nuevo text;
    registro integer;
BEGIN
    IF TG_OP = ''UPDATE'' AND OLD.precio = NEW.precio AND OLD.stock = NEW.stock THEN
           RETURN NEW;
    END IF;
    IF TG_OP <> ''INSERT'' THEN
        anterior := ''precio=''||OLD.precio||'', stock=''||OLD.stock; registro := OLD.id_producto;
    END IF;
    IF TG_OP <> ''DELETE'' THEN
        nuevo := ''precio=''||NEW.precio||'', stock=''||NEW.stock; registro := NEW.id_producto;
    END IF;
    INSERT INTO auditoria(tabla, operacion, id_registro, dato_anterior, dato_nuevo) VALUES (''producto'', TG_OP, registro, anterior, nuevo);
    RETURN NULL;
END;
';
CREATE TRIGGER tr_auditar_producto AFTER INSERT OR UPDATE OR DELETE ON producto FOR EACH ROW EXECUTE FUNCTION auditar_producto();

INSERT INTO producto(nombre, precio, stock) VALUES ('Temporal', 1000, 10);
SELECT * FROM auditoria ORDER BY id_aud;
UPDATE producto SET precio = 1200 WHERE nombre = 'Temporal';
SELECT * FROM auditoria ORDER BY id_aud;
UPDATE producto SET nombre = 'Temporal renombrado' WHERE nombre = 'Temporal';
SELECT COUNT(*) AS auditorias_esperadas_2 FROM auditoria;
DELETE FROM producto WHERE nombre = 'Temporal renombrado';
COMMIT;
SELECT * FROM auditoria ORDER BY id_aud;

DO '
BEGIN
    IF NOT ((SELECT COUNT(*) FROM auditoria) = 3
        AND (SELECT COUNT(*) FROM auditoria WHERE operacion = ''INSERT'' AND dato_anterior IS NULL AND dato_nuevo LIKE ''%1000%'') = 1
        AND (SELECT COUNT(*) FROM auditoria WHERE operacion = ''UPDATE'' AND dato_anterior LIKE ''%1000%'' AND dato_nuevo LIKE ''%1200%'') = 1
        AND (SELECT COUNT(*) FROM auditoria WHERE operacion = ''DELETE'' AND dato_nuevo IS NULL) = 1) THEN
        RAISE EXCEPTION ''FALLO: auditoria completa'';
    END IF;
    RAISE NOTICE ''OK: auditoria completa'';
END;
';

SELECT 'ITEM 3 - Detalle' AS etapa;

CREATE OR REPLACE FUNCTION validar_detalle() RETURNS trigger LANGUAGE plpgsql AS '
DECLARE
    disponible integer;
    vigente numeric;
    estado_actual varchar;
BEGIN
    SELECT estado INTO STRICT estado_actual FROM pedido WHERE id_pedido = NEW.id_pedido FOR UPDATE;
    IF estado_actual <> ''ABIERTO'' THEN
        RAISE EXCEPTION ''Pedido cerrado'' USING ERRCODE = ''P2002'';
    END IF;
    SELECT stock, precio INTO STRICT disponible, vigente FROM producto WHERE id_producto = NEW.id_producto FOR UPDATE;
    IF disponible < NEW.cantidad THEN
        RAISE EXCEPTION ''Stock insuficiente producto % (disponible %, pedido %)'', NEW.id_producto, disponible, NEW.cantidad USING ERRCODE = ''P2001'';
    END IF;
    NEW.precio_unitario := vigente; RETURN NEW;
END;
';
CREATE TRIGGER tr_validar_detalle BEFORE INSERT ON detalle_pedido FOR EACH ROW EXECUTE FUNCTION validar_detalle();
CREATE OR REPLACE FUNCTION descontar_stock() RETURNS trigger LANGUAGE plpgsql AS '
BEGIN
    UPDATE producto SET stock = stock-NEW.cantidad WHERE id_producto = NEW.id_producto;
    INSERT INTO movimiento_inventario(id_producto, id_pedido, tipo, cantidad) VALUES (NEW.id_producto, NEW.id_pedido,''SALIDA'', NEW.cantidad);
    RETURN NULL;
END;
';
CREATE TRIGGER tr_stock AFTER INSERT ON detalle_pedido FOR EACH ROW EXECUTE FUNCTION descontar_stock();

BEGIN;

INSERT INTO pedido(id_cliente) VALUES (1);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (currval(pg_get_serial_sequence('pedido', 'id_pedido')), 1, 2);

SELECT * FROM producto ORDER BY id_producto;
SELECT * FROM pedido ORDER BY id_pedido;
SELECT * FROM detalle_pedido ORDER BY id_detalle;
SELECT * FROM movimiento_inventario ORDER BY id_mov;
SELECT * FROM auditoria ORDER BY id_aud;

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad, precio_unitario) VALUES (currval(pg_get_serial_sequence('pedido', 'id_pedido')), 2, 1, 1);

SELECT * FROM detalle_pedido ORDER BY id_detalle;

DO '
BEGIN
    IF NOT ((SELECT stock FROM producto WHERE id_producto = 1) = 18
        AND (SELECT COUNT(*) FROM detalle_pedido WHERE id_producto = 1 AND precio_unitario = 50000 AND cantidad = 2) = 1
        AND (SELECT COUNT(*) FROM detalle_pedido WHERE id_producto = 2 AND precio_unitario = 25000) = 1
        AND (SELECT COUNT(*) FROM movimiento_inventario WHERE tipo = ''SALIDA'') = 2
        AND (SELECT COUNT(*) FROM auditoria) = 5) THEN
        RAISE EXCEPTION ''FALLO: precio impuesto y stock descontado'';
    END IF;
    RAISE NOTICE ''OK: precio impuesto y stock descontado'';
END;
';

SAVEPOINT prueba_error;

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
ROLLBACK TO SAVEPOINT prueba_error;
ROLLBACK;

SELECT 'ITEM 4 - Total y pedido cerrado' AS etapa;

CREATE OR REPLACE FUNCTION total_pedido() RETURNS trigger LANGUAGE plpgsql AS '
BEGIN
    IF TG_OP = ''INSERT'' THEN
        UPDATE pedido SET total = total+NEW.cantidad*NEW.precio_unitario WHERE id_pedido = NEW.id_pedido;
    ELSE
        UPDATE pedido SET total = total-OLD.cantidad*OLD.precio_unitario WHERE id_pedido = OLD.id_pedido;
    END IF;
    RETURN NULL;
END;
';
CREATE TRIGGER tr_total AFTER INSERT OR DELETE ON detalle_pedido FOR EACH ROW EXECUTE FUNCTION total_pedido();
CREATE OR REPLACE FUNCTION proteger_pedido() RETURNS trigger LANGUAGE plpgsql AS '
BEGIN
    IF TG_OP = ''INSERT'' THEN
        IF NEW.total <> 0 OR NEW.estado <> ''ABIERTO'' THEN
            RAISE EXCEPTION ''Pedido nuevo debe iniciar abierto y en cero'';
        END IF;
        RETURN NEW;
    END IF;
    IF TG_OP = ''UPDATE'' AND NEW.total <> OLD.total AND pg_trigger_depth() = 1 THEN
     RAISE EXCEPTION ''El total es automatico'' USING ERRCODE = ''P2004'';
    END IF;
    IF OLD.estado <> ''ABIERTO'' THEN
        RAISE EXCEPTION ''Pedido cerrado'' USING ERRCODE = ''P2002'';
    END IF;
    IF TG_OP = ''DELETE'' THEN
        RAISE EXCEPTION ''No se elimina la cabecera; gestione sus detalles'';
    END IF;
    RETURN NEW;
END;
';
CREATE TRIGGER tr_pedido_cerrado BEFORE INSERT OR UPDATE OR DELETE ON pedido FOR EACH ROW EXECUTE FUNCTION proteger_pedido();
CREATE OR REPLACE FUNCTION proteger_detalle() RETURNS trigger LANGUAGE plpgsql AS '
DECLARE
    e varchar;
BEGIN
    IF TG_OP = ''UPDATE'' THEN
        RAISE EXCEPTION ''Detalle inmutable: elimine y vuelva a insertar'';
    END IF;
    SELECT estado INTO STRICT e FROM pedido WHERE id_pedido = OLD.id_pedido FOR UPDATE;
    IF e <> ''ABIERTO'' THEN
        RAISE EXCEPTION ''Pedido cerrado'' USING ERRCODE = ''P2002'';
    END IF;
    UPDATE producto SET stock = stock+OLD.cantidad WHERE id_producto = OLD.id_producto;
    INSERT INTO movimiento_inventario(id_producto, id_pedido, tipo, cantidad) VALUES(OLD.id_producto, OLD.id_pedido,''ENTRADA'', OLD.cantidad);
    RETURN OLD;
END;
';
CREATE TRIGGER tr_proteger_detalle BEFORE UPDATE OR DELETE ON detalle_pedido FOR EACH ROW EXECUTE FUNCTION proteger_detalle();

BEGIN;

INSERT INTO pedido(id_cliente) VALUES (1);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (currval(pg_get_serial_sequence('pedido', 'id_pedido')), 1, 2);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (currval(pg_get_serial_sequence('pedido', 'id_pedido')), 2, 3);

SELECT * FROM pedido;

DO '
BEGIN
    IF NOT ((SELECT COUNT(*) FROM pedido WHERE total = 175000) = 1) THEN
        RAISE EXCEPTION ''FALLO: total de dos lineas'';
    END IF;
    RAISE NOTICE ''OK: total de dos lineas'';
END;
';

DELETE FROM detalle_pedido WHERE id_pedido = currval(pg_get_serial_sequence('pedido', 'id_pedido')) AND id_producto = 2;
DO '
BEGIN
    IF NOT ((SELECT COUNT(*) FROM pedido WHERE total = 100000) = 1
        AND (SELECT stock FROM producto WHERE id_producto = 2) = 30) THEN
        RAISE EXCEPTION ''FALLO: total y devolucion al eliminar'';
    END IF;
    RAISE NOTICE ''OK: total y devolucion al eliminar'';
END;
';

SELECT * FROM pedido;
DO '
BEGIN
    BEGIN
        UPDATE pedido SET total = 1 WHERE estado = ''ABIERTO'';
        RAISE EXCEPTION ''Se esperaba rechazo del total'';
    EXCEPTION WHEN SQLSTATE ''P2004'' THEN
        RAISE NOTICE ''OK: total manual rechazado'';
    END;
END;
';

UPDATE pedido SET estado = 'ENTREGADO' WHERE id_pedido = currval(pg_get_serial_sequence('pedido', 'id_pedido'));
SAVEPOINT cerrado;

DO '
BEGIN
    BEGIN
        UPDATE pedido SET estado = ''CANCELADO'' WHERE id_pedido = currval(pg_get_serial_sequence(''pedido'', ''id_pedido''));
        RAISE EXCEPTION ''FALLO: se esperaba error de negocio'';
    EXCEPTION WHEN SQLSTATE ''P2002'' THEN
        RAISE NOTICE ''OK: error de negocio esperado (P2002)'';
    END;
END;
';
ROLLBACK TO SAVEPOINT cerrado;

DO '
DECLARE
    id_cerrado integer;
BEGIN
    SELECT id_pedido INTO STRICT id_cerrado FROM pedido WHERE estado = ''ENTREGADO'';
    BEGIN
        INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad)
        VALUES (id_cerrado, 1, 1);
        RAISE EXCEPTION ''Se esperaba rechazo de pedido cerrado'';
    EXCEPTION WHEN SQLSTATE ''P2002'' THEN
        RAISE NOTICE ''OK: insertar detalle en pedido cerrado rechazado'';
    END;
    BEGIN
        DELETE FROM detalle_pedido WHERE id_pedido = id_cerrado;
        RAISE EXCEPTION ''Se esperaba rechazo de borrado'';
    EXCEPTION WHEN SQLSTATE ''P2002'' THEN
        RAISE NOTICE ''OK: eliminar detalle de pedido cerrado rechazado'';
    END;
END;
';

ROLLBACK;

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
