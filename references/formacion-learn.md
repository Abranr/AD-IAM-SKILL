# Formación oficial de Microsoft Learn

Catálogo del rol **Administrador de identidades y acceso**, consultado el 2026-12-22: 39 elementos (30 módulos, 8 rutas y 1 curso).

La página `https://learn.microsoft.com/es-es/training/browse/?roles=identity-access-admin` carga la lista con JavaScript. Para leerla actualizada usa la API del catálogo:
`https://learn.microsoft.com/api/catalog/?locale=es-es&role=identity-access-admin`

URL de un módulo: `https://learn.microsoft.com/es-es/training/modules/<slug>/`. De una ruta: `.../training/paths/<slug>/`. Para leer su contenido, `microsoft_docs_fetch` sobre el módulo da las unidades, y sobre cada unidad da el texto. Si la traducción es confusa, cambia `es-es` por `en-us`.

## Active Directory local

| Módulo | Min | Slug | Referencia local |
|--------|-----|------|------------------|
| Diseño de un bosque de dominio único | 65 | `design-single-domain-active-directory-forest` | [arquitectura](arquitectura.md) |
| Diseño multidominio o de varios bosques | 80 | `design-multi-domain-forest-trust` | [arquitectura](arquitectura.md) |
| Migración a AD DS | 30 | `active-directory-domain-services-migration` | [despliegue-migracion](despliegue-migracion.md) |
| Autenticación de AD DS y protección de Kerberos | 118 | `active-directory-authentication-kerberos` | [kerberos-cuentas-servicio](kerberos-cuentas-servicio.md) |
| Solución de problemas de Active Directory | 57 | `troubleshoot-active-directory` | [troubleshooting](troubleshooting.md) |
| Solución de problemas de GPO avanzadas | 150 | `advanced-group-policy-troubleshooting` | [gpo-diagnostico](gpo-diagnostico.md) |
| Inscripción y renovación del certificado | 115 | `certificate-autoenrollment` | [certificados-inscripcion](certificados-inscripcion.md) |
| Conjunto de parámetros ML-DSA en AD CS | 25 | `certificate-services-post-quantum-certificate-chain` | [certificados-inscripcion](certificados-inscripcion.md) |

## Entra ID e híbrido

Referencia local: [entra-id](entra-id.md) e [hibrido-entra](hibrido-entra.md), y por tema: identidades externas, [identidades-externas](identidades-externas.md); recursos de Azure e IA, [azure-rbac](azure-rbac.md); SSO y registro de aplicaciones, [aplicaciones-sso](aplicaciones-sso.md); ID Protection y supervisión, [supervision-riesgo](supervision-riesgo.md); métodos, [metodos-autenticacion](metodos-autenticacion.md).

| Módulo | Min | Slug |
|--------|-----|------|
| Introducción a Microsoft Entra ID | 31 | `understand-azure-active-directory` |
| Exploración de identidades en Entra ID | 48 | `explore-identity-azure-active-directory` |
| Configuración inicial de Entra ID | 50 | `implement-initial-configuration-of-azure-active-directory` |
| Crear, configurar y administrar identidades | 64 | `create-configure-manage-identities` |
| Identidades externas | 72 | `implement-manage-external-identities` |
| Proyecto guiado: identificador externo | 108 | `entra-external-identities` |
| Identidades híbridas | 70 | `implement-manage-hybrid-identity` |
| Laboratorios de identidad y acceso | 65 | `get-started-identity-access-labs` |
| Autenticación de usuario | 52 | `manage-user-authentication` |
| Métodos de autenticación | 29 | `manage-implement-authentication-methods` |
| Acceso condicional | 65 | `plan-implement-administer-conditional-access` |
| Entra ID Protection | 55 | `manage-azure-active-directory-identity-protection` |
| Acceso a recursos de Azure | 33 | `implement-access-management-for-azure-resources` |
| SSO de aplicaciones empresariales | 41 | `implement-monitor-integration-of-enterprise-apps-for-sso` |
| Registro de aplicaciones | 48 | `implement-app-registration` |
| Administración de derechos | 55 | `plan-implement-entitlement-management` |
| Revisión de acceso | 50 | `plan-implement-manage-access-review` |
| Acceso con privilegios (PIM) | 62 | `plan-implement-privileged-access` |
| Flujos de trabajo de ciclo de vida | 45 | `automate-identity-lifecycle-workflows` |
| Supervisión y mantenimiento de Entra ID | 36 | `monitor-maintain-azure-active-directory` |
| Entra Agent ID | 58 | `introduction-entra-agent-id` |
| Identidad para cargas de trabajo de IA | 38 | `entra-ai-understand` |

## Rutas y curso del rol

| Elemento | Duración | Slug |
|----------|----------|------|
| Ruta: solución de administración de identidades con Entra ID | 256 min | `implement-identity-management-solution` |
| Ruta: tareas básicas de identidad y acceso | 253 min | `perform-basic-identity-access-tasks` |
| Ruta: configuración y control de derechos | 203 min | `configure-manage-entitlement-microsoft-entra-id` |
| Ruta: protección de la infraestructura de identidades de IA | 191 min | `entra-ai-secure-workloads` |
| Ruta: supervisión de cargas de IA en Azure | 95 min | `monitor-ai-workloads-on-azure` |
| Ruta: gobernanza de cargas de IA y DLP | 54 min | `ai-workloads-governance` |
| Ruta: autenticación, autorización y RBAC para IA | 52 min | `manage-iam-for-ai-workloads-on-azure` |
| Ruta: acceso de red para cargas de IA | 20 min | `manage-network-access-ai-workloads` |
| Curso SC-5008: configuración y control de derechos | 1 día | `https://learn.microsoft.com/es-es/training/courses/sc-5008/` |

## Fuera del filtro, pero imprescindible para AD

Resumen de esos conceptos: [fundamentos-ad-ds](fundamentos-ad-ds.md).

El filtro por rol no muestra las rutas clásicas de AD DS:

| Ruta | Slug | Examen |
|------|------|--------|
| Deploy and manage AD DS (8 módulos) | `deploy-manage-active-directory-domain-services` | AZ-802 |
| Deploy and manage identity infrastructure (6 módulos) | `deploy-manage-identity-infrastructure` | |
| Active Directory Domain Services, incluye AD CS (5 módulos) | `active-directory-domain-services` | |

Módulos sueltos útiles: `manage-active-directory-domain-services-use-powershell-cmdlets` y `guided-project-administer-active-directory-domain-services`.

## Orden de estudio sugerido

Es una propuesta de esta skill, no un itinerario oficial. Para quien administra o audita un entorno híbrido:

1. **Base de AD**: ruta `active-directory-domain-services`.
2. **Autenticación**: módulo de Kerberos, seguido de solución de problemas de AD.
3. **Directivas y PKI**: GPO avanzadas, inscripción de certificados.
4. **Entra ID**: ruta `implement-identity-management-solution`, que incluye identidad híbrida.
5. **Control de acceso**: autenticación, acceso condicional, ID Protection.
6. **Gobierno**: PIM, revisiones, derechos, ciclo de vida.
7. **Diseño y novedades**: bosques, migración, Agent ID, ML-DSA.

## Certificación SC-300

Áreas del examen según la guía vigente desde el 2026-10-28:

| Área | Peso |
|------|------|
| Identidades de usuario (incluye híbrida) | 20 a 25 % |
| Autenticación y administración de acceso | 25 a 30 % |
| Identidades de carga de trabajo | 20 a 25 % |
| Gobierno de identidades | 20 a 25 % |

Pide familiaridad con AD DS, PowerShell y KQL. Confirma la guía antes de planificar: `microsoft_docs_fetch(url="https://learn.microsoft.com/credentials/certifications/resources/study-guides/sc-300")`.

Al ayudar a estudiar, explica con palabras propias, propone un ejercicio de laboratorio y enlaza la unidad. No reproduzcas preguntas de examen ni las respuestas de las evaluaciones de los módulos.

## Vídeo y podcast

Se leyeron las notas publicadas de cada episodio, no el audio ni la imagen. Contrasta fechas y licencias con Learn.

| Episodio | Para qué |
|----------|----------|
| [General Motors: 200 000 personas a passkeys](https://entra.news/p/how-general-motors-moved-200000-people) | Errores reales al quitar SMS: altas, teléfono nuevo, invitados, planta |
| [De SMS a passkeys](https://entra.news/p/from-sms-mfa-to-passkeys-a-practical) | Plan de migración, con una persona de producto de Microsoft |
| [Qué passkey para cada usuario](https://entra.news/p/which-passkey-should-your-users-get) | Tipos, respaldo y criptografía poscuántica |
| [Tokens robados y Global Secure Access](https://entra.news/p/stolen-tokens-agents-and-universal) | Red compatible y evaluación continua |
| [AD es más difícil de defender que Entra](https://entra.news/p/microsoft-security-architect-active) | Orden para reducir AD: aplicaciones primero, después usuarios y grupos |
| [Diseñar AD con seguridad desde el inicio](https://powershell.org/podcast/2026-08-03-the-powershell-podcast-engineering-ad-from-the-ground-up-so-security-is-not-an-afterthought-with-evgenij-smirnov/) | Aislamiento de niveles, rutas de escalada, copias de DC sin cifrar |
