# Catálogo de acceso condicional

Conjunto de partida por tipo de persona, para diseñar o completar el del tenant. La estructura por personas procede del marco de acceso condicional de Microsoft y de ConditionalAccessBaseline. Principios y orden de despliegue: [entra-id.md](entra-id.md).

Compara lo que hay con `Test-EntraCoberturaCA.ps1`; crea las básicas en solo informe con `New-EntraCASoloInforme.ps1`.

## Numeración

| Rango | Persona |
|-------|---------|
| CA000 a CA099 | Global |
| CA100 a CA199 | Administradores |
| CA200 a CA299 | Empleados |
| CA300 a CA399 | Usuarios usados como cuenta de servicio |
| CA400 a CA499 | Invitados |
| CA500 a CA599 | Agentes de IA |

Nombre: número, persona, objetivo, recurso, plataforma y control. Un **grupo de exclusión por directiva**, además del de emergencia: así se ve quién se salta cada control, y se puede revisar y caducar.

## Directivas

| Persona | Directiva | Notas |
|---------|-----------|-------|
| Global | Bloquear autenticación heredada | Clientes `other` y `exchangeActiveSync` |
| Global | Bloquear código de dispositivo y transferencia de autenticación | Ver abajo |
| Global | MFA para registrar o unir dispositivos | Desactivar el ajuste equivalente del dispositivo |
| Global | Proteger el registro de información de seguridad | Con pase temporal para la primera vez |
| Global | Bloquear países no usados | Reduce ruido, no detiene a un atacante con VPN |
| Administradores | MFA resistente a suplantación | Los métodos deben estar registrados antes |
| Administradores | Sesión corta y sin navegador persistente | Frecuencia según el rol |
| Administradores | Solo desde PAW | Filtro de dispositivos |
| Empleados | MFA en todos los recursos | |
| Empleados | Riesgo de usuario y de inicio de sesión, por separado | P2 |
| Empleados | Dispositivo conforme o unido híbrido | Probar por plataforma |
| Empleados | Bloquear plataformas desconocidas | La plataforma se deduce de datos que el cliente puede falsear |
| Empleados | Protección de aplicaciones en móviles | |
| Cuentas de servicio | Solo desde ubicaciones de confianza | Temporal: el objetivo es eliminar estas cuentas |
| Invitados | MFA y solo aplicaciones permitidas | Decidir si se confía en la MFA del tenant de origen |
| Cargas de trabajo | Ubicación y riesgo de la entidad de servicio | Workload ID Premium. Solo entidades de un tenant, asignadas directamente: no por grupo, ni identidades administradas |
| Agentes | Bloquear agentes de riesgo alto | Entra Agent ID |

## Código de dispositivo

Microsoft lo considera de alto riesgo: el atacante inicia el flujo y la víctima escribe el código en una página legítima. Recomienda bloquearlo donde sea posible.

1. **Inventario**: registros de inicio de sesión con `Authentication protocol = Device code flow` y con `Original transfer method = Device code flow`. El segundo muestra sesiones posteriores que siguen marcadas.
2. **Excepciones**: grupo con las cuentas de recurso de Teams que lo necesitan. Es una excepción permanente y por cuenta, no por aplicación: solo cuentas de recurso.
3. **Directiva**: todos los usuarios, todos los recursos, condición de flujos de autenticación, bloquear. Excluir emergencia, el grupo de excepciones y el recurso Device Registration Service (`01cb2876-7ebd-4aa4-9cc9-d28bd4d359a9`) si se registran dispositivos así.
4. Solo informe, revisar, activar.

En Graph: `conditions.authenticationFlows.transferMethods = "deviceCodeFlow,authenticationTransfer"`.

Quien use Azure CLI o herramientas en servidores sin navegador lo notará: ofrecer inicio con navegador o intermediario, y para automatización identidad administrada o federación.

## Errores habituales

| Error | Consecuencia |
|-------|--------------|
| Riesgo de usuario y de inicio de sesión en la misma directiva | Se exigen las dos condiciones a la vez y casi nunca se aplica |
| Varios controles con "uno de los seleccionados" | Se cumple con el más débil |
| Excluir una aplicación de "todos los recursos" | Antes dejaba sin control ciertos permisos básicos de Graph. Desde marzo de 2026 Microsoft los evalúa por fases: puede aparecer MFA donde no la había. La base de MFA debería ir sin exclusiones de recursos |
| Grupos de exclusión que edita soporte | Saltarse MFA equivale a agregarse a un grupo |
| Directiva en solo informe durante meses | Apariencia de control sin efecto |
| Emergencia excluida solo en algunas | Bloqueo total cuando más se necesita |

## Validar

- What If para cada persona y escenario, y cuentas de prueba reales.
- Libro de deficiencias de acceso condicional y resultados de solo informe.
- Guardar el JSON con `Export-IAMLineaBase.ps1` antes y después.
- Alertar de todo cambio en directivas, ubicaciones con nombre y grupos de exclusión.

## Red compatible contra el robo de tokens

Con el cliente de Global Secure Access en los equipos, un token de refresco robado no sirve desde otra máquina. Incluida en P1.

1. Activa la señalización de acceso condicional en Global Secure Access, Settings, Session management, Adaptive access. Aparece la ubicación *All Compliant Network locations*.
2. Directiva: todos los usuarios y recursos; red, cualquiera **excepto** esa ubicación; control, bloquear.
3. Excluye las cuentas de emergencia y, si se inscriben equipos, *Microsoft Intune* y *Microsoft Intune Enrollment*.
4. Solo informe, revisar quién no pasa por esa red, piloto con una aplicación, ampliar.

Límites: la señal vale solo en tu tenant; un token de acceso robado sigue vivo hasta caducar en aplicaciones sin evaluación continua (CAE); el tráfico de Android puede no pasar con el perfil de Microsoft solo: pruébalo. No desactives la señalización con la directiva activa: bloquearía a todos.

Fuente: https://learn.microsoft.com/entra/global-secure-access/how-to-compliant-network

## Herramientas de administración solo para quien administra

Cualquier usuario puede leer mucho del directorio con PowerShell o Graph Explorer. Microsoft recomienda una directiva que **bloquee** a todos los usuarios, salvo un grupo de administradores y desarrolladores, en estos recursos:

| Recurso | Id. de aplicación |
|---------|-------------------|
| Windows Azure Service Management API | `797f4846-ba00-4fd7-ba43-dac1f8f63013` |
| Microsoft Graph Command Line Tools | `14d82eec-204b-4c2f-b7e8-296a70dab67e` |
| Graph Explorer | `de8bc8b5-d9f9-48b1-a8ad-b748da725064` |

- Si no aparece al elegirla, falta su entidad de servicio: `New-MgServicePrincipal -AppId <id>` la crea (**cambio**).
- Excluye las cuentas de emergencia y empieza en solo informe: hay usuarios de negocio con scripts propios.
- No detiene a quien use otra aplicación cliente o un token robado: reduce ruido y abuso casual, no sustituye a los permisos.

Fuente: https://learn.microsoft.com/security/saf/scenarios/minimize-damage/ai-enabled-attacks-secure-high-privilege-accounts

## Fuentes

- https://learn.microsoft.com/azure/architecture/guide/security/conditional-access-framework
- https://learn.microsoft.com/entra/identity/conditional-access/policy-block-authentication-flows
- https://learn.microsoft.com/entra/identity/conditional-access/policy-teams-devices-device-code-flow
- https://learn.microsoft.com/entra/identity/conditional-access/concept-enforcement-resource-exclusions
- https://learn.microsoft.com/entra/identity/conditional-access/workload-identity
- https://github.com/j0eyv/ConditionalAccessBaseline
