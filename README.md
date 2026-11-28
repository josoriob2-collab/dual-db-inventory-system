# Dual DB Inventory System

Proyecto final de Base de Datos II orientado a la gestión de pedidos e inventario de una tienda. La implementación se desarrolla en PostgreSQL y Oracle, utilizando restricciones, triggers, procedimientos almacenados y transacciones para garantizar la integridad de los datos.

## Tecnologías

| Tecnología                   | Aplicación                                                 |
| ---------------------------- | ---------------------------------------------------------- |
| PostgreSQL                   | Motor relacional y desarrollo en PL/pgSQL.                 |
| Oracle AI Database 26ai Free | Motor relacional y desarrollo en PL/SQL.                   |
| IntelliJ IDEA                | Administración de conexiones y ejecución de consultas SQL. |
| Git y GitHub                 | Control de versiones.                                      |
| Mermaid                      | Representación del modelo de datos y los procesos.         |

Los scripts son independientes del IDE y pueden ejecutarse mediante los clientes nativos de cada motor.

## Reglas de negocio

- El precio de venta se obtiene del catálogo de productos.
- La cantidad vendida no puede superar el stock disponible.
- Cada venta descuenta existencias y registra un movimiento de salida.
- El total del pedido se calcula a partir de sus detalles.
- Los pedidos entregados o cancelados no pueden modificarse.
- Los cambios de precio y stock se registran en la tabla de auditoría.

## Modelo entidad-relación

El modelo está compuesto por seis tablas y cinco relaciones mediante claves foráneas. La tabla `auditoria` es independiente para conservar el historial de operaciones, incluso después de eliminar un producto.

```mermaid
erDiagram
    direction LR
    CLIENTE ||--o{ PEDIDO : realiza
    PEDIDO ||--o{ DETALLE_PEDIDO : contiene
    PEDIDO o|--o{ MOVIMIENTO_INVENTARIO : genera
    DETALLE_PEDIDO }o--|| PRODUCTO : referencia
    MOVIMIENTO_INVENTARIO }o--|| PRODUCTO : registra

    CLIENTE {
        integer id_cliente PK
        varchar nombre
        varchar email UK
    }

    PEDIDO {
        integer id_pedido PK
        integer id_cliente FK
        timestamp fecha
        varchar estado
        decimal total
    }

    DETALLE_PEDIDO {
        integer id_detalle PK
        integer id_pedido FK
        integer id_producto FK
        integer cantidad
        decimal precio_unitario
    }

    PRODUCTO {
        integer id_producto PK
        varchar nombre
        decimal precio
        integer stock
    }

    MOVIMIENTO_INVENTARIO {
        integer id_mov PK
        integer id_producto FK
        integer id_pedido FK
        varchar tipo
        integer cantidad
        timestamp fecha
    }

    AUDITORIA {
        integer id_aud PK
        varchar tabla
        varchar operacion
        integer id_registro
        varchar dato_anterior
        varchar dato_nuevo
        varchar usuario
        timestamp fecha
    }
```

Los tipos representados son lógicos. PostgreSQL utiliza `INTEGER`, `VARCHAR` y `NUMERIC`; Oracle utiliza `NUMBER` y `VARCHAR2`. La relación entre un movimiento y un pedido es opcional, por lo que `id_pedido` admite valores nulos en `movimiento_inventario`.

## Estructura del repositorio

```text
dual-db-inventory-system/
├── database/
│   ├── oracle/
│   │   ├── 01_modelo_datos.sql
│   │   ├── 02_auditoria.sql
│   │   ├── 03_detalle_inventario.sql
│   │   ├── 04_total_pedido_cerrado.sql
│   │   └── 05_transacciones.sql
│   ├── postgres/
│   │   ├── 01_modelo_datos.sql
│   │   ├── 02_auditoria.sql
│   │   ├── 03_detalle_inventario.sql
│   │   ├── 04_total_pedido_cerrado.sql
│   │   └── 05_transacciones.sql
│   ├── iniciar_oracle.sql
│   ├── iniciar_postgres.sql
│   ├── actividad_final_oracle.sql
│   ├── actividad_final_postgres.sql
│   ├── concurrencia_oracle.sql
│   └── concurrencia_postgres.sql
├── ejecutar.bat
├── ejecutar.ps1
├── .gitignore
└── README.md
```

## Ejecución

Se requiere un servidor PostgreSQL u Oracle accesible y una cuenta administrativa. No se necesita instalar ambos motores para probar uno de ellos. El repositorio contiene los datos iniciales y reconstruye el entorno local; no se conecta a la base de datos de otro integrante.

### Windows

Ejecutar `ejecutar.bat` desde la raíz del repositorio y seleccionar el motor. El lanzador busca el cliente en el PATH y en directorios habituales. Si no lo encuentra, solicita autorización para descargar los binarios x64 de EDB o los paquetes Basic Light y SQL*Plus de Oracle Instant Client. Comprueba SHA-256 y guarda los archivos en `.clients/`, excluida de Git. No instala el servidor ni cambia el PATH del sistema. La descarga requiere Internet y puede requerir el redistribuible Visual C++ de Microsoft.

| Parámetro               | PostgreSQL                | Oracle                             |
| ----------------------- | ------------------------- | ---------------------------------- |
| Host                    | localhost                 | localhost                          |
| Puerto                  | 5432                      | 1521                               |
| Conexión administrativa | postgres (base y usuario) | system, servicio FREEPDB1          |
| Entorno creado          | tienda, esquema public    | usuario y esquema TIENDA en la PDB |
| Usuario de pruebas      | administrador indicado    | tienda                             |

Las contraseñas corresponden a cada instalación. El cliente las solicita de forma interactiva. Para Oracle, la clave de creación debe empezar por letra y tener 12 a 30 caracteres alfanuméricos; si TIENDA ya existe, se ignora ese valor y se solicita su clave real. No se modifica su contraseña. La cuenta administrativa necesita permisos para crear usuarios y asignar privilegios y cuota. Se debe utilizar una PDB de pruebas, no CDB$ROOT.

### Ejecución directa con clientes nativos

PostgreSQL:

```bash
psql -X -h localhost -p 5432 -U postgres -d postgres -f database/iniciar_postgres.sql
```

Oracle:

```bash
sqlplus -L system@//localhost:1521/FREEPDB1 @database/iniciar_oracle.sql //localhost:1521/FREEPDB1
```

Los scripts de inicio solicitan confirmación antes de recrear las tablas de `tienda`. Se reutiliza el entorno si existe. Debe ser exclusivo de pruebas: las tablas de la actividad se eliminan y recrean. Los cinco ítems se ejecutan en orden, con comprobaciones y resultados en consola. La concurrencia se ejecuta por separado en dos sesiones.

### Clientes gráficos

Una vez creado el entorno, IntelliJ o DBeaver pueden conectarse con los parámetros anteriores y las credenciales locales. Los archivos numerados de PostgreSQL contienen las mismas etapas del script integral y capturan los errores de negocio previstos. Se ejecutan en orden, una sola vez por ciclo de pruebas. Los cuerpos PL/pgSQL utilizan literales SQL entre comillas simples, con comillas internas duplicadas y `standard_conforming_strings` activado, para evitar problemas de separación de sentencias con delimitadores de dólar en clientes gráficos. Los archivos numerados de Oracle permiten reproducir cada ítem en orden. En PostgreSQL se utilizan transacciones explícitas y en Oracle confirmación manual y DBMS_OUTPUT habilitado. Los archivos `iniciar_postgres.sql` e `iniciar_oracle.sql` son exclusivos de los clientes nativos y preparan el entorno antes de invocar el script integral.

Los archivos `actividad_final_postgres.sql` y `actividad_final_oracle.sql` no contienen comandos de configuración de los clientes. En IntelliJ se abre el archivo integral correspondiente, se asigna la conexión a `tienda.public` o `TIENDA`, y se ejecuta como script completo, en una sola sesión y deteniendo la ejecución ante errores inesperados. PostgreSQL requiere modo Tx: Auto, sin transacción externa; Oracle requiere Tx: Manual y delimitación de bloques PL/SQL mediante `/`. Habilitar DBMS_OUTPUT para visualizar los mensajes Oracle. La ejecución integral recrea las tablas: usar un entorno exclusivo de pruebas. Las pruebas de errores previstos se capturan dentro de bloques SQL/PL, conservando los COMMIT, ROLLBACK y SAVEPOINT explícitos. En Oracle las pruebas identifican el último pedido mediante MAX(id_pedido), por lo que no deben ejecutarse simultáneamente con otras sesiones que creen pedidos.

Distribuciones: [EDB PostgreSQL](https://www.enterprisedb.com/download-postgresql-binaries), [Oracle Instant Client](https://www.oracle.com/database/technologies/instant-client/winx64-64-downloads.html).

## 1. Modelo de datos

Se emplean claves primarias autogeneradas mediante `IDENTITY`, restricciones `CHECK` y `UNIQUE`, claves foráneas e índices sobre las cinco referencias del modelo.

| Cliente        | Correo          |
| -------------- | --------------- |
| Juan Rodríguez | juan@correo.com |
| Luis Gómez     | luis@correo.com |

| Producto | Precio (COP) | Stock inicial |
| -------- | -----------: | ------------: |
| Teclado  | 50.000       | 20            |
| Mouse    | 25.000       | 30            |
| Monitor  | 600.000      | 5             |

Los nombres de prueba se insertan mediante literales Unicode en PostgreSQL (`U&`) y `UNISTR` en Oracle.

## 2. Auditoría de productos

El trigger `tr_auditar_producto` se ejecuta después de una inserción, actualización o eliminación. Registra la operación, el identificador del producto, los valores anteriores y nuevos, el usuario y la fecha. Las actualizaciones que no modifican el precio ni el stock no generan registros.

Un trigger `BEFORE` permite validar o ajustar los datos antes de la operación; un trigger `AFTER` actúa después de ella. Los triggers de fila se ejecutan por cada registro afectado, a diferencia de los triggers de sentencia.

PostgreSQL utiliza `OLD`, `NEW` y `TG_OP`; Oracle utiliza `:OLD`, `:NEW`, `INSERTING`, `UPDATING` y `DELETING`.

La relación entre `producto` y `auditoria` es funcional, no referencial. El trigger conserva los datos históricos sin exigir que el producto siga existiendo.

```mermaid
flowchart LR
    P[PRODUCTO] -->|INSERT / UPDATE / DELETE| T[tr_auditar_producto]
    T --> A[AUDITORIA]
```

## 3. Control de inventario

El trigger `tr_validar_detalle` bloquea el producto mediante `SELECT ... FOR UPDATE`, valida la disponibilidad y asigna el precio vigente. Después de insertar el detalle, `tr_stock` descuenta las unidades y registra una salida de inventario. La actualización del producto activa el trigger de auditoría.

```mermaid
flowchart TD
    A[Inserción del detalle] --> B[Bloqueo del producto]
    B --> C{Stock suficiente}
    C -->|No| D[Error de negocio]
    C -->|Sí| E[Asignación del precio vigente]
    E --> F[Registro del detalle]
    F --> G[Descuento de stock]
    G --> H[Movimiento de salida]
    G --> I[Auditoría del producto]
    F --> J[Actualización del total]
```

| Prueba                  | Resultado esperado                         |
| ----------------------- | ------------------------------------------ |
| Venta de dos teclados   | Stock de 20 a 18 y movimiento de salida.   |
| Precio manipulado       | Sustitución por el precio del catálogo.    |
| Stock insuficiente      | Rechazo de la operación.                   |
| Descuento de inventario | Registro de auditoría del cambio de stock. |

PostgreSQL utiliza `RAISE EXCEPTION` para comunicar errores de negocio y Oracle utiliza `RAISE_APPLICATION_ERROR`.

## 4. Total y estado del pedido

El trigger `tr_total` incrementa o reduce el total en función de la cantidad y el precio unitario del detalle. El cálculo incremental evita consultar la propia tabla de detalles dentro de un trigger de fila, lo que en Oracle puede producir el error de tabla mutante `ORA-04091`.

`tr_pedido_cerrado` protege la cabecera de los pedidos y el total automático. `tr_proteger_detalle` impide modificar directamente las líneas y devuelve las existencias al eliminar un detalle de un pedido abierto. En esta implementación, cancelar un pedido no implica una devolución automática del inventario.

| Prueba                               | Resultado esperado    |
| ------------------------------------ | --------------------- |
| Pedido con dos teclados y tres mouse | Total de 175.000 COP. |
| Eliminación de los tres mouse        | Total de 100.000 COP. |
| Modificación de un pedido entregado  | Operación rechazada.  |

## 5. Transacciones

El procedimiento `registrar_pedido(cliente, producto, cantidad)` registra la cabecera y el detalle como una unidad de trabajo. Los triggers mantienen sincronizados el inventario, los movimientos, el total y la auditoría.

| Prueba        | Escenario                                                         | Resultado esperado                              |
| ------------- | ----------------------------------------------------------------- | ----------------------------------------------- |
| COMMIT        | Dos teclados y tres mouse.                                        | Pedido completo confirmado.                     |
| ROLLBACK      | Un teclado y 99 monitores.                                        | Ningún cambio del pedido permanece.             |
| SAVEPOINT     | Un mouse, intento fallido de 99 monitores y compra de un monitor. | Se confirman el mouse y el monitor.             |
| Procedimiento | Registro válido e inválido.                                       | El válido se confirma; el inválido se revierte. |

Las pruebas consultan el estado de productos, pedidos, detalles, movimientos y auditoría antes y después de las operaciones. Cada prueba presenta dos resultados agrupados (ANTES y DESPUÉS), con las columnas `etapa`, `tabla`, `id_registro` y `datos`. Se conservan los registros de las cinco tablas consultadas; las tablas vacías se identifican con el texto `(sin registros)`. El procedimiento almacenado se comprueba con un caso válido y otro inválido, para un total de diez resultados de estado. Las aserciones y las transacciones permanecen independientes de la presentación.

### Propiedades ACID

| Propiedad    | Aplicación                                                          |
| ------------ | ------------------------------------------------------------------- |
| Atomicidad   | El pedido se registra completo o se revierte.                       |
| Consistencia | Las restricciones y triggers preservan las reglas de negocio.       |
| Aislamiento  | Los bloqueos de fila controlan el acceso concurrente al inventario. |
| Durabilidad  | Los cambios confirmados mediante `COMMIT` permanecen almacenados.   |

En PostgreSQL, un error dentro de una transacción explícita deja la transacción abortada hasta ejecutar `ROLLBACK` o `ROLLBACK TO SAVEPOINT`. En Oracle, el error revierte la sentencia fallida y el resto de la transacción requiere una reversión explícita cuando corresponda.

## Concurrencia

La simulación considera dos sesiones independientes que compiten por cinco monitores disponibles. Juan solicita tres unidades y Luis intenta adquirir otras tres. El bloqueo de la fila impide que ambos utilicen simultáneamente el mismo stock.

```mermaid
sequenceDiagram
    participant J as Juan
    participant B as Base de datos
    participant L as Luis
    J->>B: Solicita 3 monitores
    B-->>J: Stock local 2, fila bloqueada
    L->>B: Solicita 3 monitores
    Note over B,L: Espera por bloqueo de fila
    J->>B: COMMIT
    B-->>L: Stock insuficiente
    L->>B: ROLLBACK
    L->>B: Nuevo pedido de 2 monitores
    L->>B: COMMIT
    Note over B: Stock final esperado de 0
```

| Cliente        | Cantidad esperada | Total esperado (COP) |
| -------------- | ----------------: | -------------------: |
| Juan Rodríguez | 3                 | 1.800.000            |
| Luis Gómez     | 2                 | 1.200.000            |

La prueba se encuentra en [concurrencia_postgres.sql](database/concurrencia_postgres.sql) y [concurrencia_oracle.sql](database/concurrencia_oracle.sql). Cada archivo contiene las operaciones correspondientes a las dos sesiones. Los archivos utilizan bloques con variables locales, sin comandos exclusivos de psql o SQL*Plus.

Abrir dos consolas independientes del mismo motor y verificar que sus identificadores de sesión sean distintos. En PostgreSQL usar Tx: Auto con `BEGIN` explícito; en Oracle, Tx: Manual y DBMS_OUTPUT habilitado. Ejecutar los pasos por separado: preparación (una sola vez), compra de Juan sin confirmar, compra de Luis en la segunda sesión, COMMIT de Juan, ROLLBACK de Luis tras el error y nueva compra de dos unidades. Finalmente consultar los resultados. No ejecutar el archivo entero de una vez. El ajuste inicial de stock es exclusivo del entorno de pruebas y conserva los pedidos históricos.

## Informe de la actividad

Las capturas de ejecución y los resultados de las pruebas de ambos motores se presentan en el informe PDF de entrega.

## Conclusión

El diseño concentra las reglas de negocio en los motores de bases de datos, de modo que su cumplimiento no depende de una aplicación externa. La implementación emplea mecanismos equivalentes de PostgreSQL y Oracle para mantener la integridad del inventario y los pedidos, con diferencias propias de sus lenguajes procedurales y del manejo de transacciones.
