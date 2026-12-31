# Aplicaciones en Entra: registro, permisos y SSO

Para integrar, revisar o diagnosticar una aplicación. La evaluación previa está en [iam-arquitectura](iam-arquitectura.md); el riesgo, en `Get-EntraAplicacionesRiesgo.ps1`. Verificado en Learn el 2026-12-22.

## Registro y aplicación empresarial

| | Registro de aplicación | Aplicación empresarial (entidad de servicio) |
|--|------------------------|----------------------------------------------|
| Es | La definición: permisos pedidos, URI, credenciales | La presencia en **tu** tenant: quién entra, qué se consintió |
| Dónde vive | Solo en el tenant del desarrollador | En cada tenant que la usa |
| Retirar acceso | No basta | Deshabilítala o quita asignaciones y permisos |

Las aplicaciones de terceros solo aparecen como aplicación empresarial. Las credenciales pueden estar en **los dos** sitios: revisa ambos.

## Permisos

| | Delegados (scopes) | De aplicación (app roles) |
|--|--------------------|---------------------------|
| Actúa | En nombre del usuario: nunca más que él | Sola, sobre **todos** los datos que cubra |
| `Files.Read.All` lee | Los archivos que ve ese usuario | Todos los del tenant |
| Consiente | El usuario, o un administrador para todos | Solo un administrador |
| Queda como | `oauth2PermissionGrant` | `appRoleAssignment` |

- Pedido no es concedido: el registro muestra lo que pide; la aplicación empresarial, lo que tiene.
- Un permiso delegado alto en manos de un administrador vale tanto como el administrador.
- Para acotar un permiso de aplicación: `Sites.Selected` en SharePoint y RBAC para aplicaciones en Exchange, en lugar de `.All`.

**Consentimiento**: solo a editores verificados y permisos de bajo impacto, con flujo de solicitud al administrador. Ante una aplicación desconocida ya consentida, deshabilítala primero y elimina después: así conservas la evidencia. Ver [respuesta-incidentes](respuesta-incidentes.md).

## Elegir protocolo y flujo

| Aplicación | Usa |
|------------|-----|
| Web moderna, SPA, móvil | OIDC con código de autorización y **PKCE** |
| Comercial sin OIDC | SAML |
| Servicio sin usuario en Azure | Identidad administrada |
| Servicio fuera de Azure | Federación; si no se puede, certificado; el secreto, último recurso |
| Web interna con Kerberos | Proxy de aplicación o Private Access, con delegación restringida |

Evita el flujo implícito, la contraseña del usuario enviada por la aplicación (ROPC) y el código de dispositivo.

## SSO con SAML

1. Crea la aplicación desde la galería, o "no de la galería".
2. Identificador (Entity ID) y URL de respuesta (ACS) **exactos**, solo HTTPS.
3. Identificador de usuario: uno que no cambie ni se reasigne. El correo cambia; `user.objectid` o el número de empleado, no.
4. Envía solo los atributos necesarios. Si usas grupos, limita a los asignados: con más de 150 (SAML) o 200 (JWT) la lista no va en el token.
5. Activa **Asignación requerida** y asigna un grupo.
6. Prueba con un usuario normal, no con un administrador.
7. Conserva la cuenta local de emergencia de la aplicación, en la bóveda y con alerta.
8. Desactiva el inicio de sesión local para el resto: si no, el SSO se esquiva.

### Certificado de firma

- Dura **3 años** por defecto; no se edita, se crea otro.
- Avisos a 60, 30 y 7 días, hasta 5 direcciones: pon un buzón compartido.
- Renovar sin corte: crea el nuevo con fechas solapadas, cárgalo en la aplicación, actívalo en Entra y prueba. Si la aplicación solo admite uno, hazlo en ventana.
- Que siga funcionando con el certificado caducado significa que la aplicación **no valida la fecha**: anótalo como hallazgo.

### Errores frecuentes

| Código | Causa probable |
|--------|----------------|
| AADSTS50105 | Usuario sin asignar |
| AADSTS700016 | Identificador que no existe en el tenant |
| AADSTS50011 | URL de respuesta que no coincide |
| AADSTS65001 | Falta consentimiento |
| AADSTS7000215, AADSTS7000222 | Secreto erróneo, o caducado |
| AADSTS53003 | Bloqueo por acceso condicional |

Bucles de inicio de sesión: reloj del servidor, cookies de terceros o proxy que cambia HTTPS por HTTP. *Probar inicio de sesión único* en el portal muestra la respuesta SAML sin herramientas externas.

## Credenciales de aplicaciones

- Directiva de administración de aplicaciones: prohibir secretos nuevos o limitar su duración, con excepciones.
- Dos responsables por aplicación, personas activas. Un propietario puede **añadirse una credencial** y actuar como ella: trátalo como un acceso con privilegios.
- Bloqueo de propiedades de instancia activado en aplicaciones multitenant.
- Rotación: agrega la nueva, despliega, comprueba uso, retira la anterior.

## Alta de una aplicación

- [ ] Evaluación aprobada: [evaluacion-integracion](../assets/evaluacion-integracion.md).
- [ ] Permisos mínimos justificados uno a uno.
- [ ] Asignación requerida y grupo con responsable.
- [ ] Acceso condicional aplicado y probado.
- [ ] Aprovisionamiento SCIM, o proceso de baja escrito.
- [ ] Registros enviados al SIEM.
- [ ] Vencimiento de certificado o secreto en el calendario.

## Retirar una

Deshabilita el inicio de sesión → espera un ciclo de negocio (incluye cierres mensuales) → revisa la última actividad → quita permisos y credenciales → elimina. Se puede restaurar durante 30 días.

## Fuentes

- [Permisos y consentimiento](https://learn.microsoft.com/entra/identity-platform/permissions-consent-overview)
- [Certificados de SSO](https://learn.microsoft.com/entra/identity/enterprise-apps/tutorial-manage-certificates-for-federated-single-sign-on)
- `microsoft_docs_search(query="AADSTS error codes authentication")`
