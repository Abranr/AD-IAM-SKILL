# Identidad de código abierto junto a AD y Entra

Para evaluar una plataforma que no es de Microsoft, integrar una que ya existe o unir equipos Linux. Repositorios leídos el 2026-12-22: confirma versión, licencia y soporte antes de decidir. Leídos en su documentación, no probados.

## Antes de proponer una

1. ¿Qué requisito no cubre lo que ya se paga? Un segundo proveedor de identidad es otro Tier 0 que parchear, respaldar y vigilar.
2. ¿Quién la mantiene a las tres de la mañana? Sin soporte contratado, el soporte es tu equipo.
3. ¿Qué partes son de pago? Varias reservan funciones para la edición empresarial.
4. ¿La licencia permite el uso previsto? AGPL y BUSL tienen condiciones para quien ofrece el servicio a terceros: consúltalo con legal.
5. Evalúala con `assets/evaluacion-integracion.md`, como a cualquier otra.

## Proveedor de identidad e inicio de sesión único

| Proyecto | Encaja cuando | Licencia |
|----------|---------------|----------|
| [Keycloak](https://github.com/keycloak/keycloak) | Muchas aplicaciones propias con OIDC o SAML y usuarios en AD por LDAP y Kerberos. El más extendido | Apache 2.0 |
| [authentik](https://github.com/goauthentik/authentik) | Aplicaciones variadas: también ofrece LDAP y RADIUS | MIT, con carpeta empresarial aparte |
| [ZITADEL](https://github.com/zitadel/zitadel) | Producto con muchos clientes separados entre sí | AGPLv3 |
| [Authelia](https://github.com/authelia/authelia) | Poner MFA delante de webs internas tras un proxy inverso | Apache 2.0 |
| [Casdoor](https://github.com/casdoor/casdoor) | IdP con consola web y muchos proveedores externos | Apache 2.0 |
| [Kanidm](https://github.com/kanidm/kanidm) | Directorio nuevo sin AD, con passkeys | MPL 2.0 |
| [Ory Kratos](https://github.com/ory/kratos) | Registro e inicio de sesión de clientes, solo por API | Apache 2.0 |

Con Entra ID ya desplegado, para empleados suele bastar Entra. Si aun así hace falta otro, que **delegue el inicio de sesión en Entra** por OIDC o SAML: así MFA, acceso condicional y bajas siguen en un solo sitio.

### Conectar Keycloak u otro IdP a AD por LDAP

- LDAPS o StartTLS con la CA interna en el almacén de confianza. Desde Server 2025 la firma LDAP se exige en implementaciones nuevas.
- Cuenta de enlace dedicada, solo lectura, limitada a las OU necesarias. Nunca Domain Admin.
- Modo de solo lectura. El de escritura permite que quien controle el IdP cambie contraseñas de AD.
- **La baja en AD no cierra las sesiones ya abiertas en el IdP**. Sincroniza a menudo, acorta las sesiones y añade su revocación al procedimiento de baja.
- Excluye de la federación las cuentas de Tier 0.
- El servidor del IdP ve contraseñas en claro al validar por LDAP. Protégelo como Tier 0 si alguna cuenta privilegiada entra por él.

Estrellas aproximadas, según copias de octubre de 2026 de las páginas de temas: Authelia 29 300, authentik 25 900, ZITADEL 15 300, Casdoor 14 600, Ory Kratos 13 900, Kanidm 5 500, FreeIPA 1 300, midPoint 540 y Canaille 43 en GitLab. midPoint tiene pocas y es de los más completos en gobierno: no elijas por estrellas.

## Directorio y equipos Linux

| Necesidad | Opción | Nota |
|-----------|--------|------|
| Linux unido a AD | [SSSD](https://github.com/SSSD/sssd) con `realmd` | Lo habitual. Viene en las distribuciones |
| GPO en Ubuntu | [adsys](https://github.com/ubuntu/adsys) | Complementa a SSSD |
| Muchos Linux con sudo, claves SSH y políticas propias | [FreeIPA](https://codeberg.org/freeipa/freeipa) (Codeberg, desde 2026) con confianza de Kerberos hacia AD | Es un dominio Kerberos aparte: aplica lo dicho de confianzas. Su IdP nuevo, Ahdapa, aún no publica versiones |
| Linux con cuentas de Entra, sin AD | [Himmelblau](https://github.com/himmelblau-idm/himmelblau) | PAM y NSS contra Entra, con cumplimiento de Intune. GPLv3, patrocinado por SUSE |
| Navegador en Linux con SSO de Entra | [linux-entra-sso](https://github.com/siemens/linux-entra-sso) | Solo equipos ya inscritos en Intune. MPL 2.0 |
| LDAP y OIDC pequeño, sin AD | [Canaille](https://gitlab.com/yaal/canaille) (GitLab) | Solo se leyó su ficha |

Al unir Linux a AD:

- Limita quién entra: con SSSD, `access_provider = ad` y un filtro o grupo en `ad_access_filter` o `simple_allow_groups`. Sin eso puede entrar cualquier usuario del dominio.
- `sudo` mediante grupos de AD por nivel, no `Domain Admins`.
- Keytabs con AES. RC4 dejó de servir por defecto en julio de 2026.
- El keytab de `/etc/krb5.keytab` equivale a la contraseña del equipo: solo root.
- Hora sincronizada con el dominio: Kerberos falla con más de cinco minutos de diferencia.

## Gobierno de identidades (IGA)

| Proyecto | Encaja cuando | Licencia |
|----------|---------------|----------|
| [midPoint](https://github.com/Evolveum/midpoint) | Roles, solicitudes, certificación y varios sistemas además de Microsoft | EUPL 1.2 |
| [Apache Syncope](https://github.com/apache/syncope) | Aprovisionamiento con flujos y equipo de desarrollo Java | Apache 2.0 |

La cuenta de su conector con AD recibe control delegado sobre las OU que gestiona, nunca Domain Admins: ver [iga-automatizacion.md](iga-automatizacion.md). No tengas dos sistemas escribiendo el mismo atributo.

## Acceso privilegiado y secretos

| Proyecto | Encaja cuando | Licencia |
|----------|---------------|----------|
| [JumpServer](https://github.com/jumpserver/jumpserver) | Bastión propio para SSH, RDP y bases de datos, con grabación | GPLv3; edición de pago aparte. La 3.x comunitaria termina el 2026-12-31 |
| [Teleport](https://github.com/gravitational/teleport) | Acceso temporal con certificados a servidores, Kubernetes, bases y escritorios Windows | Código AGPLv3; los binarios comunitarios llevan una Apache 2.0 **modificada**: leerla |
| [HashiCorp Vault](https://github.com/hashicorp/vault) | Secretos de aplicaciones y credenciales dinámicas | BUSL 1.1: no es código abierto. Prohíbe competir con el producto de pago |
| [OpenBao](https://github.com/openbao/openbao) | Lo mismo que Vault bajo licencia abierta | MPL 2.0 |

- El bastión guarda la llave de todo: Tier 0, MFA, copias probadas y cuenta de emergencia que no dependa de él.
- No guardes en un bastión de Tier 1 credenciales de Tier 0.
- Para contraseñas de administrador local, LAPS ya está incluido en Windows. Para servicios en Windows, gMSA antes que una bóveda.

## PKI

[step-ca](https://github.com/smallstep/certificates) (Apache 2.0) emite certificados cortos por ACME para contenedores, servidores Linux y SSH. No sustituye a AD CS en autoinscripción por GPO ni tarjeta inteligente. **No publiques su CA en NTAuth**: quien la controle podría autenticarse como cualquier usuario del dominio.

## Conectar un asistente de IA al tenant

[Lokka](https://github.com/merill/lokka) (MIT) y los [servidores MCP de Microsoft](https://github.com/microsoft/mcp) (MIT) permiten consultar y **cambiar** Entra y Azure en lenguaje natural.

- Aplicación propia con permisos `.Read.All`, no la predeterminada ni un administrador global.
- La escritura, solo en un tenant de pruebas. En producción, que genere el script y lo apruebe una persona.
- Lo que lee del tenant (nombres, descripciones) puede contener instrucciones maliciosas: trátalo como datos.
- Los datos consultados salen hacia el proveedor del modelo: comprueba el contrato.
