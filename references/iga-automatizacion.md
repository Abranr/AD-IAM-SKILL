# IGA, conectores y flujos automatizados

Funciones 5, 6 y 7.

## Agentes y conectores Microsoft

| Componente | Para qué | Alta disponibilidad | Actualización |
|------------|----------|---------------------|---------------|
| Connect Sync | AD a Entra ID | Activo y pasivo (staging) | Automática en algunas versiones; planificar |
| Agente de aprovisionamiento | Cloud Sync, aplicaciones locales, RR. HH. | Varios agentes | Solo algunas versiones son automáticas |
| ECMA Connector Host | Aplicaciones SQL, LDAP, web, PowerShell | Un agente activo y otro pasivo por centro de datos | Manual |
| Agente de PTA | Validar contraseñas en AD | Tres o más | Solo versiones mayores son automáticas |
| Conector de red privada | Application Proxy y Private Access | Dos o más por grupo | Automática |
| Protección de contraseñas | Lista prohibida en AD: agente en cada DC y proxy | Dos proxies | Proxy automático; agente de DC manual |
| Sensor de Defender for Identity | Detección | Todos los DC, AD CS, AD FS y Connect (activo y staging) | Automática |

Trampas documentadas:

- Un mismo agente **no** sirve a la vez para aplicaciones locales y para Cloud Sync o RR. HH.
- El certificado autofirmado del ECMA Host caduca a los dos años y es solo para pruebas. Usa uno de CA y vigila la fecha.
- El conector ECMA no admite cambios del atributo de anclaje: elige uno inmutable.
- Los agentes solo abren conexiones **salientes**: no hay que publicar puertos.
- PTA no conmuta sola a PHS si fallan los agentes.
- Para aplicaciones SCIM locales se recomiendan dos agentes activos por aplicación.

Ficha por integración: sistema, protocolo, dirección, frecuencia, cuenta o credencial, caducidad, permisos, volumen, propietario, alerta y procedimiento si se detiene.

## API e identidades de integración

- Orden de preferencia de credenciales: identidad administrada, credencial federada, certificado, secreto.
- Permiso delegado si actúa un usuario; de aplicación solo si no hay ninguno. Empieza por `Read`.
- En Graph: paginación (`-All` o `@odata.nextLink`), reintento con `Retry-After` ante 429 y consultas delta para sincronizar.
- Registra quién llamó, qué cambió y el identificador de correlación. Nunca el secreto.
- SCIM: `externalId` inmutable, `active=false` para la baja en lugar de borrar, operaciones PATCH idempotentes, filtro por identificador y punto de conexión `/Schemas`.

## Ciclo de vida

| Evento | Disparador | Acciones | Control |
|--------|-----------|----------|---------|
| **Alta** | Fecha de ingreso | Crear deshabilitada, atributos, grupos por rol, licencia, credencial temporal | No otorgar privilegios automáticamente |
| **Cambio** | Puesto, área o jefe | Agregar lo nuevo **y quitar lo anterior** | Sin retirada hay acumulación de privilegios |
| **Baja** | Fecha u orden urgente | Deshabilitar, revocar sesiones, cambiar contraseña, retirar grupos, transferir datos | Baja urgente en minutos, con prueba |
| **Reingreso** | Mismo identificador | Reactivar sin devolver accesos antiguos | Aprobación nueva |
| **Externo** | Contrato | Caducidad y patrocinador | Revisión trimestral |

### Reglas para automatizar

1. **Clave de unión inmutable** (`employeeID`), nunca nombre o correo.
2. **Modo plan primero**: calcular y mostrar diferencias antes de escribir.
3. **Umbral de seguridad**: detener si las bajas superan un porcentaje. Un archivo de RR. HH. truncado parece una baja masiva.
4. **Idempotencia**: ejecutarlo dos veces no cambia nada más.
5. **Fuera de alcance**: Tier 0, cuentas de servicio, de emergencia e integradas.
6. **Reconciliación**: informar huérfanas (en AD y no en RR. HH.) y ausentes; no borrarlas solas.
7. **Registro** antes y después, suficiente para revertir.

`Sync-IAMCicloVida.ps1` aplica estas reglas contra AD: sin `-Aplicar` solo muestra el plan. `Invoke-IAMBaja.ps1` cubre la baja urgente en AD y Entra.

En Entra ID Governance, los equivalentes son flujos de ciclo de vida, paquetes de acceso y revisiones: ver [entra-id.md](entra-id.md).

## Baja urgente

Orden de Microsoft para entorno híbrido: deshabilitar en AD, cambiar la contraseña dos veces, deshabilitar en Entra, revocar sesiones y deshabilitar dispositivos. Dos límites que hay que comunicar:

- El token de acceso ya emitido dura una hora por defecto, salvo aplicaciones con CAE.
- La sesión propia de cada aplicación hay que cortarla en la aplicación.

## Roles y separación de funciones

- Modela primero el rol básico por área, después el funcional; lo excepcional se solicita con caducidad.
- Si un rol tiene un solo usuario, no es un rol.
- Matriz de incompatibilidades por proceso: crear y aprobar, solicitar y otorgar, desarrollar y desplegar, administrar y auditar.
- En paquetes de acceso la incompatibilidad es **unidireccional**: configúrala en ambos.

## Certificación de accesos

Revisa el propietario del recurso, no TI. Muestra último uso y origen del acceso. Sin respuesta, se retira, salvo cuentas críticas. Una campaña con 100 % de aprobación rápida no es evidencia de control: mide la tasa de retirada.

Campaña, paso a paso: alcance por riesgo (privilegiados y financieros primero), datos con titular, puesto y último uso, revisor con suplente, plazo con escalado, retirada **verificada en el sistema de destino** y evidencia archivada. Frecuencia orientativa: privilegiados cada trimestre, resto semestral o anual, según la norma aplicable.

## Vocabulario por fabricante

Comprobado en diciembre de 2026 con documentación pública de SailPoint y Okta y guías de certificación de Saviynt. La última fila no se pudo comprobar: confírmala con el fabricante.

| Concepto | Microsoft Entra | SailPoint | Saviynt | Okta |
|----------|-----------------|-----------|---------|------|
| Sistema conectado | Aplicación con aprovisionamiento | Source | Security System, Endpoint | App integration |
| Acceso concreto | Rol de aplicación, grupo | Entitlement | Entitlement | Entitlement, grupo |
| Conjunto solicitable | Paquete de acceso | Access Profile, Role | Enterprise Role, Application Role | Entitlement bundle |
| Revisión | Revisión de acceso | Certification campaign | Campaign | Access Certifications (campaign) |
| Separación de funciones | Paquetes incompatibles | Separation of Duties | SOD Ruleset | Separation of duties rules |
| Alcance a red local | Agente de aprovisionamiento | Virtual Appliance | Cliente de conexión | Agente de AD |

## Métricas

Tiempo de alta y de baja, cuentas huérfanas, aplicaciones con SSO y con aprovisionamiento, accesos retirados por campaña, privilegios permanentes, fallos de conector sin atender.

## Fuentes

- https://learn.microsoft.com/entra/identity/app-provisioning/on-premises-application-provisioning-architecture
- https://learn.microsoft.com/entra/identity/app-provisioning/use-scim-to-provision-users-and-groups
- https://learn.microsoft.com/entra/identity/users/users-revoke-access
- https://learn.microsoft.com/entra/id-governance/entitlement-management-access-package-incompatible
