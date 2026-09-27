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

## Mejoras técnicas identificadas durante el desarrollo

- Completar validación de permisos (RF-32) en los módulos Productos, POS y Usuarios (ya implementado como patrón de referencia en Gastos)
- Usar códigos de estado HTTP semánticamente correctos (403 Forbidden en vez de 500) cuando se rechaza una acción por falta de permisos
- Persistencia del carrito de venta en POS al navegar entre pantallas (por ejemplo, usando localStorage)
- Permitir crear una venta bajo pedido manualmente desde POS, independientemente de si hay stock suficiente
- Encriptación de contraseñas con BCryptPasswordEncoder (actualmente en texto plano, documentado como decisión consciente de alcance en TROUBLESHOOTING.md del repo omnigestion-backend)
- Sticky footer perfecto en todas las pantallas (actualmente el footer aparece después del contenido, no siempre anclado al fondo de la ventana)

Última actualización: 27/09/2026
