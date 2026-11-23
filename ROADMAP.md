# Roadmap — Trabajo futuro (v2.0)

Este documento reúne las funcionalidades identificadas durante el desarrollo de v1.0 que quedaron fuera del alcance del prototipo académico, para ser desarrolladas en una etapa posterior (fin de cuatrimestre) o consideradas en el Plan de Tareas Post-Cursada de la tesis.

---

## Funcionalidades de negocio

- Entidad Cliente/Contactos, para no re-solicitar datos en ventas bajo pedido recurrentes
- Módulo de Proveedores y Solicitud de Pedidos: entidad Supplier (proveedor), con actualización masiva de precios por porcentaje (ej. "el proveedor sube 4%" recalcula automáticamente el costPrice de los productos asociados) y comparador entre proveedores. Se integra con el sistema de Stock: cuando el sistema detecta que un producto está por debajo de su cantidad mínima (o se queda sin stock durante una venta en POS), ofrece generar una Solicitud de Pedido al proveedor correspondiente con un clic, en vez de solo mostrar un aviso pasivo. Se considera además una sección de navegación propia ("Solicitar Pedido") donde el Dueño puede ver y gestionar el estado de las solicitudes hechas a proveedores (pendiente, confirmada, recibida), separado del flujo de venta al cliente (Pedido Pendiente del cliente final). Absorbe la entrada anterior de "recordatorio de reposición de stock al detectar faltante durante una venta".
- Devolución de productos con reembolso de dinero, relacionada a la venta original
- Seña/anticipo con penalidad por cancelación de pedidos bajo pedido
- Dashboard con resumen del negocio (ventas del día, productos más vendidos, alertas de stock consolidadas), incluyendo versión mobile
- Notificaciones push de stock bajo
- Asistente por voz/texto con IA
- Módulo de Agenda (turnos)
- Carga de facturas por foto con IA (Gemini API) — la subida de imagen del comprobante ya está implementada en v1.0 (endpoint POST /api/expenses/{id}/receipt, tanto en frontend web como mobile); falta la lectura automática del comprobante con IA para completar los campos (nombre, categoría, fecha, monto) automáticamente.
- Notificaciones externas a clientes
- Sincronización/backup entre modo local y modo cloud operando de forma conjunta
- Edición de gastos registrados (RF-28); la eliminación con motivo obligatorio (RF-39) ya está en v1.0
- Pantalla de configuración para activar y desactivar módulos (RF-40); el backend ya expone `/api/modules`, pero no tiene interfaz

## Mejoras técnicas identificadas durante el desarrollo

- Permitir crear una venta bajo pedido manualmente desde POS, independientemente de si hay stock suficiente
- Sticky footer perfecto en todas las pantallas (actualmente el footer aparece después del contenido, no siempre anclado al fondo de la ventana)
- HTTPS en el modo local (en la red del comercio, Nginx y el backend siguen atendiendo por HTTP; la demo pública ya usa HTTPS)
- Uso de BigDecimal en todos los importes (ventas, precios y gastos todavía usan Double)
- Sesión persistente en la app mobile (actualmente el token se guarda solo en memoria y se pierde al cerrar la app)
- Revisión formal de seguridad según OWASP
- Corregir la pantalla «Ventas del día», que hoy lista todas las ventas y no solo las del día

## Mejoras técnicas completadas

- Validación de permisos (RF-32) en Productos, POS y Usuarios, además de Gastos (SCRUM-26)
- Persistencia del carrito de venta en POS al navegar entre pantallas, mediante localStorage (SCRUM-28)
- Encriptación de contraseñas con BCrypt, con migración de las contraseñas en texto plano al iniciar sesión (SCRUM-48)
- Registro cerrado: solo el owner autenticado puede crear usuarios (SCRUM-49)
- Autenticación con Spring Security y códigos HTTP correctos: 401 sin token o con token inválido, 403 por falta de permisos (SCRUM-50)
- Rechazo de tokens de usuarios desactivados o eliminados (SCRUM-51)
- Secretos (contraseña de base de datos, clave JWT, usuario owner inicial) en variables de entorno con `.env.example` (SCRUM-52)
- Subida segura de imágenes: solo JPG, PNG y WEBP de hasta 10 MB, guardadas con nombre aleatorio (SCRUM-53)
- Operaciones de ventas y stock transaccionales, con validación de reglas de stock (SCRUM-54)
- Eliminación de gastos solo para el owner y con motivo obligatorio (SCRUM-55)
- URLs relativas de API e imágenes en el frontend web, con proxy Nginx hacia el backend (SCRUM-45)
- Guards de ruta, interceptor con token y manejo de 401, y mensajes de error del backend visibles en el frontend web (SCRUM-56)
- Limpieza de la app mobile: eliminación del encabezado X-User-Id, URL de API de producción y mensajes de error del backend (SCRUM-57)
- Limpieza de infraestructura: healthcheck de PostgreSQL, puerto 5432 solo en localhost y script de carga inicial idempotente (SCRUM-58)
- Tests del backend actualizados y estructurados con Arrange-Act-Assert (SCRUM-59)
- Demo pública en https://demo.omnigestion.app: VPS con Docker, nginx del host con HTTPS (Let's Encrypt), datos ficticios y reinicio nocturno de los datos a las 04:00, hora del servidor (23/11/2026); el modo local sigue en HTTP
- Historial de precios por producto (RF-06) y movimientos de stock (RF-13)
- Stock mínimo editable desde la web, con validación en el backend (RF-12)
- Foto del comprobante de gasto (RF-23)
- Filtros de gastos y totales por categoría (RF-24, RF-26 y RF-27)
- Categoría personalizada «Otra…» (RF-25) con sugerencia de categorías similares (RF-35, `GET /api/expenses/categories/suggest`)
- Pantalla «Datos del negocio» para el Dueño (RF-47)
- Precio de costo oculto para los empleados sin el permiso `product.edit`
- Orígenes CORS configurables con la variable `APP_CORS_ALLOWED_ORIGINS`
- Filtro de fecha inválido responde HTTP 400
- `index.html` sin caché en el navegador, para que después de un deploy se cargue la versión nueva

Última actualización: 23/11/2026
