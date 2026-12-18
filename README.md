# FarmiQ

Plataforma de Gestión de Stock para Botica Elna (proyecto BuscaFarma).

## Estructura

- `api/`: API REST en Node.js + Express y migraciones SQL
- `mobile/`: app Flutter con dos interfaces: **cliente** y **personal de botica** (panel de stock)
- `db/`: base de datos completa en un solo script (`bash db/crear_base_de_datos.sh`)
- `web/`: reservado para un panel web futuro (el panel del personal hoy vive en la app)

## Requisitos

Docker Desktop (en Windows, con WSL2) y Git.

## Puesta en marcha

1. Crear los archivos de configuración:

        cp .env.example .env
        cp api/.env.example api/.env

   En `api/.env`, reemplazar `JWT_SECRET` por una clave propia (`openssl rand -hex 32`).

2. Levantar la base de datos y la API:

        docker compose up -d --build

3. Crear las tablas y los datos de prueba (elige una):

        docker compose exec api npm run migrar
        bash db/crear_base_de_datos.sh          # alternativa: todo en un solo script

4. Comprobar:

        curl http://localhost:3000/api/v1/health
        curl http://localhost:3000/api/v1/health/db

## Pruebas

Con los contenedores levantados y las migraciones aplicadas:

    docker compose exec api npm test

## Cuentas de prueba

| Rol | Correo | Contraseña |
|---|---|---|
| Cliente | `cliente.prueba@farmiq.test` | `Cliente123` |
| Personal (Botica Elna) | `personal.elna@farmiq.test` | `Personal123` |
| Personal (Botica Salud Total) | `personal.saludtotal@farmiq.test` | `Personal123` |
| Personal (Botica San Martín, Barranca) | `personal.barranca@farmiq.test` | `Personal123` |

Bórralas antes de pasar a producción.

## Funciones nuevas

- **Login de cliente como entrada principal**; el acceso del personal de botica está al pie, en letra discreta.
- **Bloqueo temporal**: 5 contraseñas incorrectas seguidas para un correo bloquean el acceso 15 minutos (aviso por correo y cuenta regresiva en la app). Restablecer la contraseña lo libera. Configurable con `LOGIN_MAX_INTENTOS` y `LOGIN_BLOQUEO_MINUTOS`.
- **Geolocalización**: pestaña Sedes con mapa, radio de búsqueda y stock por botica; el detalle de un medicamento muestra qué boticas cercanas lo tienen.
- **Reservas con plazo de pago**: al reservar, el stock queda *separado* 15 minutos (`RESERVA_MINUTOS`). Si no se paga, se libera solo (barrido cada 30 s + al consultar). El pago es **simulado** (`api/src/services/pago.service.js`): tarjeta que termina en `0000` o celular que termina en `000` se rechaza.
- **Panel del personal** (otra interfaz): resumen, inventario (stock y precio, HU27), alta de productos con ficha técnica y entrega de reservas con el código de retiro.
- **Catálogo ampliado** con ficha técnica por producto y 7 boticas de prueba.
- **Carrito (HU06)**: hasta 10 productos (`CARRITO_MAX_ITEMS`); al confirmar se separa todo junto como un *pedido* y se paga con un solo cobro.
- **QR de retiro (HU10/HU11)**: tras pagar, la app muestra un QR (`FARMIQ:` + códigos). El panel del personal lo escanea con la cámara o acepta el código, valida y confirma la entrega.
- **Estado e historial (HU12/HU21)**: línea de tiempo del estado y pestañas *En curso* / *Historial* en Reservas.
- **Relacionados (HU08)**: el detalle sugiere productos relacionados y complementarios con stock.
- **Aviso de expiración (HU18)**: a 3 minutos del vencimiento (`AVISO_EXPIRACION_MINUTOS`) se avisa en la app y por correo simulado.
- **Catálogo e inventario (HU25/HU27/HU28)**: edición de ficha con imagen, alerta de productos sin actualizar en 24 h y carga masiva desde Excel o CSV (con plantilla descargable y vista previa).
- **Interfaz renovada**: guía de estilos del informe (verde #176B5D, botón Reservar naranja #F28C50, fondo #F4F4F4, tipografía Inter incluida en la app) y diseño adaptativo (barra lateral en escritorio, barra inferior en teléfono).

## Sprint 4 (sección 3.4.1.1)

- **HU12 Seguimiento**: estado actual con fecha y hora de la última actualización, refresco automático cada 30 s, la reserva vencida pasa sola a *Vencida* (con su hora) y cada cliente solo ve las suyas.
- **HU21 Historial**: ordenado de la más reciente a la más antigua, detalle completo, filtro por estado y por rango de fechas, mensaje claro si no hay resultados.
- **HU08 Sugerencias**: en el detalle y en el carrito, con nombre, presentación, precio y botica; excluye agotados, se agregan al carrito con un toque y la sección se oculta si no hay sugerencias.
- **HU18 Notificación preventiva**: bandeja de notificaciones (campana) con código, tiempo restante y acceso directo al pago; también como notificación del navegador si el cliente la activa (requiere HTTPS). Sin duplicados, nada si ya se pagó o canceló, y al vencer solo se informa el vencimiento.
- **HU27 Inventario**: cada producto muestra cuándo y quién lo actualizó, alerta de más de 24 h, filtro *Revisar stock*; al guardar se renueva la fecha. Cada botica ve solo su inventario.
- **HU28 Carga desde Excel/CSV**: valida formato, vista previa con el error de cada fila y **no deja confirmar** hasta corregir o descartar las filas con error; registra la carga con fecha y usuario (*Cargas anteriores*).
- **Concurrencia (R09)**: prueba con varios clientes reservando el mismo stock a la vez, sin sobreventa.

Tras actualizar el código, vuelve a correr `docker compose exec api npm run migrar` para aplicar la migración `016`.

## Producción (AWS)

Ver `DESPLIEGUE_AWS.md`. En resumen: `docker-compose.prod.yml` levanta PostgreSQL, la API (aplica migraciones al arrancar) y Caddy, que sirve la app web ya compilada (`deploy/web`) y la API en `/api` con HTTPS automático.

## Comandos útiles

    docker compose logs -f api   # ver logs de la API
    docker compose down          # apagar (conserva los datos)
    docker compose down -v       # apagar y borrar la base de datos

## Flujo con Git

`main` es la versión estable y `develop` integra el trabajo. Cada historia de
usuario va en una rama `feature/huNN-descripcion` y entra a `develop` con un
Pull Request revisado por otro integrante.
