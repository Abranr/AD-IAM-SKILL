# Identidades externas: invitados y otras organizaciones

Para colaborar con terceros sin perder el control. Verificado en Learn el 2026-12-22. Inventario: `Get-EntraInvitados.ps1`.

## Qué opción usar

| Necesidad | Opción |
|-----------|--------|
| Proveedor o socio que usa Teams, SharePoint o una aplicación | Colaboración B2B (invitado) |
| Canales compartidos de Teams sin crear invitados | Conexión directa B2B |
| Varios tenants de la **misma** empresa | Sincronización entre tenants |
| Clientes que se registran en tu aplicación | External ID en un tenant externo aparte |
| Que tus empleados no usen cuentas de otros tenants desde tus equipos | Restricciones de tenant v2 |
| Paquete de accesos con caducidad y aprobación | Administración de derechos con organizaciones conectadas |

No crees cuentas internas para externos: sobreviven a la relación y nadie las revisa.

## De fábrica está abierto

| Ajuste | Valor inicial | Recomendado |
|--------|---------------|-------------|
| Colaboración B2B, entrada y salida | Permitida con **todas** las organizaciones | Limitar a las conocidas si el negocio lo admite |
| Conexión directa B2B | Bloqueada | Abrir solo por organización |
| Confiar en su MFA y sus dispositivos | No | Sí, solo con socios evaluados |
| Sincronización entre tenants | Ninguna | Solo entre tenants propios |

Antes de cerrar el valor predeterminado, mide el uso: libro *Cross-tenant access activity* o `Get-MSIDCrossTenantAccessActivity` (módulo MSIdentityTools). Algunos de esos registros solo cubren 30 días: un proceso trimestral no aparecería.

Trampas:

- Usuarios y aplicaciones deben coincidir: si bloqueas a todos los usuarios externos, bloquea también todas las aplicaciones.
- Bloquear todas las aplicaciones impide leer correo cifrado, salvo que permitas `00000012-0000-0000-c000-000000000000`.
- El registro de MFA (`0000000c-0000-0000-c000-000000000000`) y los términos de uso (`d52792f4-ba38-424d-8140-ada5b883f293`) también necesitan estar permitidos.
- El canje automático solo quita el aviso si está activo en **los dos** tenants.
- Acotar a usuarios, grupos o aplicaciones y confiar en su MFA exige Entra ID P1.

## Confiar en la MFA ajena

Sin confianza, el invitado registra otra MFA en tu tenant. Con ella aceptas la suya: más cómodo, pero dependes de sus controles. Pide antes por escrito qué métodos permiten y si excluyen usuarios. No marques "dispositivo compatible" sin saber qué comprueban.

## Endurecer

- [ ] Quién puede invitar: administradores y el rol *Guest Inviter*, no todos ni los propios invitados.
- [ ] Visibilidad del directorio: la opción más restringida para invitados.
- [ ] MFA obligatoria a invitados y externos por acceso condicional.
- [ ] Ningún invitado con roles de Entra ni de Azure. Excepción documentada: proveedor gestionado, mejor con GDAP.
- [ ] Cada invitado con **patrocinador** interno.
- [ ] Acceso por paquete con caducidad, no por añadirlo a un grupo.
- [ ] Revisión de acceso trimestral que retire a quien no responda.

## Ciclo de vida

| Señal | Acción |
|-------|--------|
| Invitación sin aceptar tras 30 días | Revocar |
| 90 días sin entrar | Preguntar al patrocinador; deshabilitar 30 días; eliminar |
| Fin del contrato | Quitar accesos, revocar sesiones, eliminar |
| Dominio del socio vendido o caducado | Bloquear la organización |

Eliminar al invitado no borra lo que ya descargó ni los enlaces "cualquiera con el vínculo". Un invitado eliminado se recupera durante 30 días.

## Restricciones de tenant v2

Impiden que alguien, desde tu red o tus equipos, entre con una cuenta ajena en otro tenant para sacar datos. Son **independientes** de los ajustes de entrada y salida, que solo afectan a tus propias cuentas. Se aplican por GPO, proxy o Global Secure Access. Empieza en un grupo piloto: afectan a consultores que usan su cuenta desde tus equipos.

## Auditar cambios

Registro de auditoría de Entra, categoría `CrossTenantAccessSettings`. Alerta si alguien añade una organización, confía en su MFA o activa la sincronización de entrada: es una vía de persistencia conocida.

## Fuentes

- [Acceso entre tenants](https://learn.microsoft.com/entra/external-id/cross-tenant-access-overview)
- `microsoft_docs_search(query="tenant restrictions v2 universal Global Secure Access authentication plane")`
- `microsoft_docs_search(query="external collaboration settings guest invite restrictions guest user access")`
