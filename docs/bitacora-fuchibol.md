# Bitácora de producto · Fuchibol

> Documento de conversación. Las decisiones de abajo son propuestas, no funciones ya implementadas. No incluir nombres, contactos, comprobantes ni otros datos reales en este repositorio público.

## 2026-12-05 · Una cuenta, varios grupos

**Diego:** Una misma persona puede jugar con grupos distintos durante la semana, incluso tener dos partidos el mismo día. Cuando un grupo nuevo la invita, debería poder reutilizar su cuenta y, más adelante, llevar consigo su historial como jugador.

**Mateo:** Separaría tres cosas: quién eres, a qué grupos perteneces y a qué partidos te convocan. El día y la cancha pertenecen al partido; no definen la identidad del grupo ni del jugador.

### Propuesta para el MVP

- **Jugador:** un identificador interno aleatorio y estable (UUID). Correo verificado o teléfono, si se añade, sirven para iniciar sesión o recibir invitaciones; no son el identificador público. No pedir cédula ni mostrar contactos a otros grupos. No hacer un buscador público por correo o teléfono.
- **Grupo y membresía:** una cuenta puede pertenecer a varios grupos y tener un rol distinto en cada uno. Cada grupo tiene su propio ID y un nombre editable. Puede arrancar con un nombre sugerido, pero el nombre no es el día ni tiene que ser único.
- **Partido y convocatoria:** cada partido pertenece a un grupo y tiene fecha, hora y cancha. Así puedes estar convocado a un partido el lunes y otro el domingo, o a dos el mismo lunes. Confirmaciones, cuotas y comprobantes quedan en su partido, con acceso limitado al grupo y al rol que los necesita.
- **Invitación:** el organizador comparte un enlace por WhatsApp o por el canal que ya usa. El enlace no contiene datos personales, caduca y puede revocarse. El jugador entra con su cuenta habitual y acepta; no se le crea otro perfil. Para un invitado de un solo partido, evaluar acceso puntual sin volverlo miembro permanente.
- **Pantalla inicial:** «Mis próximos partidos», ordenados por fecha, con el nombre del grupo en cada tarjeta. Después, selector «Mis grupos». No obligar a escoger un grupo antes de ver la próxima convocatoria.

### Historial y reputación: separar utilidad de exposición

La idea de reputación es interesante, pero no lanzaría una nota global de estrellas. Primero probaría señales objetivas, como asistencia a partidos confirmados. Que el jugador pueda ver y corregir su historial; si más adelante decide compartir un resumen con otro grupo, no incluir deudas, comprobantes ni comentarios privados. Separar el cumplimiento del nivel futbolístico, y no penalizar cancelaciones del organizador, partidos suspendidos o datos sin confirmar.

### Prueba antes de construir más

Usar dos grupos reales en Cali durante cuatro fechas. Probar que una misma persona acepte ambas invitaciones con una sola cuenta, encuentre su próximo partido en segundos y no mezcle cuotas. Medir cuentas duplicadas, dudas al entrar y si los organizadores vuelven a usar el flujo sin ayuda.

### Preguntas abiertas

1. ¿Los grupos son abiertos por enlace o requieren aprobación de su organizador? ¿Cambia para invitados de un solo partido?
2. ¿El teléfono vale la fricción de verificarlo, o empezamos con correo y enlace de acceso?
3. ¿Qué datos de perfil necesita ver realmente el organizador de otro grupo?
4. ¿A quién le sirve un historial compartido y qué controles necesita el jugador antes de activarlo?
5. ¿Cuál es la app argentina para el próximo benchmark? Nombre pendiente; no tratarla todavía como una referencia verificada.
