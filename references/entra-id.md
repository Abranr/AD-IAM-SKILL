# Microsoft Entra ID: identidad y acceso en la nube

Complementa a [hibrido-entra.md](hibrido-entra.md), que cubre la sincronización con AD local. Verificado en Learn el 2026-12-22.

## AD DS y Entra ID no son lo mismo

| Aspecto | AD DS | Entra ID |
|---------|-------|----------|
| Estructura | Bosque, dominio, OU | Inquilino plano; unidades administrativas para delegar |
| Protocolos | Kerberos, NTLM, LDAP | OAuth 2.0, OpenID Connect, SAML, WS-Fed |
| Configuración | GPO | Intune y acceso condicional |
| Privilegio máximo | Enterprise y Domain Admins | Global Administrator |
| Privilegio temporal | No nativo fuera de PAM | PIM |

## Privilegios

- **Menos de cinco** Global Administrators, contando las dos cuentas de emergencia.
- Cero asignaciones activas permanentes, salvo las cuentas de emergencia. El resto, **elegibles** en PIM.
- Cuentas de administración separadas y solo en la nube: nunca sincronizadas desde AD.
- Asigna roles a grupos con "se pueden asignar roles" en lugar de a personas; ese grupo pasa a ser tan sensible como el rol.
- Global Administrator puede elevarse a los recursos de Azure: vigila ese evento.

### Ajustes de PIM

| Rol | MFA | Justificación | Aprobación | Duración |
|-----|-----|---------------|------------|----------|
| Global Administrator | Sí, resistente a suplantación | Sí | Sí | 1 hora (ejemplo de Learn) |
| Privileged Role, Privileged Authentication y Security Administrator | Sí | Sí | Sí | 1 a 4 horas |
| Otros con privilegios | Sí | Sí | Según riesgo | 2 a 8 horas (8 es el valor por defecto) |

Nombra al menos dos aprobadores distintos del solicitante. PIM guarda 30 días de historial: exporta los eventos. Reversión: convertir la asignación de elegible a activa.

### Cuentas de emergencia

- [ ] Dos o más, solo en la nube, con dominio `.onmicrosoft.com`.
- [ ] Global Administrator **activo permanente**, no elegible.
- [ ] Llave FIDO2 o certificado, distinto del método de los administradores habituales. También se les exige MFA.
- [ ] Excluidas de las directivas de acceso condicional que bloquean o restringen.
- [ ] Alerta en cada inicio de sesión y prueba al menos cada 90 días.
- [ ] Credenciales en lugares físicos separados.

## Acceso condicional

Se evalúa **después** del primer factor: no evita ataques de fuerza bruta ni bloqueos de cuenta.

Orden de despliegue: verificar cuentas de emergencia, crear en **solo informe**, revisar el impacto, activar en un grupo piloto, ampliar.

| Fase | Directiva | Licencia |
|------|-----------|----------|
| 1 | Bloquear autenticación heredada | P1 |
| 1 | Proteger el registro de información de seguridad | P1 |
| 1 | MFA resistente a suplantación para roles privilegiados | P1 |
| 2 | MFA para todos los usuarios | P1 |
| 3 | Riesgo de usuario y riesgo de inicio de sesión, en directivas **separadas** | P2 |

Conjunto completo por persona, código de dispositivo y errores habituales: [acceso-condicional-catalogo.md](acceso-condicional-catalogo.md).

Trampas:

- Dirigir una directiva a "roles de directorio" solo cubre roles integrados. No alcanza roles personalizados ni asignaciones limitadas a una unidad administrativa.
- Las directivas de usuario no afectan a entidades de servicio: requieren acceso condicional para identidades de carga de trabajo.
- Los métodos de autenticación externos no son compatibles con las intensidades de autenticación.
- Excluir "temporalmente" a un grupo es la brecha más común: revisa exclusiones con revisiones de acceso.
- Las cuentas de servicio que son usuarios fallan al exigir MFA: migrarlas a identidades administradas.

## Cambios con fecha

| Cambio | Estado |
|--------|--------|
| Directivas de riesgo heredadas de ID Protection | Retiradas el 2026-10-01: deben existir en acceso condicional |
| MFA obligatoria, fase 1 (portales de Azure, Entra, Intune y Microsoft 365) | En aplicación desde octubre de 2024 |
| MFA obligatoria, fase 2 (Azure CLI, PowerShell, IaC, API REST en crear, modificar y borrar) | Desde 2025-10-01; el aplazamiento terminó el 2026-07-01 |
| Directivas de "todos los recursos" con exclusiones | Por fases desde marzo de 2026: los permisos básicos de Graph dejan de quedar exentos |
| SMS y voz entregados por Microsoft | Se retiran desde el **2027-02-01**; administradores globales activos y externos, 2027-07-01: [metodos-autenticacion.md](metodos-autenticacion.md) |
| `memberOf` en grupos y unidades administrativas dinámicos | La versión preliminar terminó el 2026-11-03: **quedaron congelados** |
| Toma de cuentas por coincidencia estricta (hard match) | Protegida desde el 2026-07-01: [hibrido-entra.md](hibrido-entra.md) |

### Grupos dinámicos congelados por `memberOf`

Los que usaban la versión anterior no dan error: conservan los miembros que tenían, así que una baja o un cambio de puesto **ya no retira el acceso**. Afecta también a las directivas de asignación automática de paquetes de acceso.

```powershell
Get-MgGroup -All -Filter "groupTypes/any(c:c eq 'DynamicMembership')" -Property Id, DisplayName, MembershipRule, MembershipRuleProcessingState |
    Where-Object MembershipRule -match '\.memberOf\b' | Select-Object DisplayName, Id, MembershipRuleProcessingState, MembershipRule
```

Opciones: reescribir la regla con atributos (P1), o pasar a *MemberOf Next* poniendo la prioridad del grupo en *Standard* (versión preliminar, exige Entra ID Governance, se actualiza dos veces al día). Antes de reactivar uno, compara miembros actuales y esperados: el cambio puede quitar accesos de golpe.

## Ajustes del tenant

`Get-EntraConfiguracionTenant.ps1` revisa consentimiento, registro de aplicaciones, invitados, métodos de autenticación, dominios y directiva de credenciales. Para limitar secretos y certificados de aplicaciones, Microsoft recomienda bloquear secretos nuevos y una vigencia máxima de certificados de 180 días; aplícalo primero a las aplicaciones creadas a partir de una fecha y concede excepciones por aplicación.

## Gobierno de identidades

| Necesidad | Función |
|-----------|---------|
| Alta, cambio y baja automáticos | Flujos de trabajo de ciclo de vida |
| Solicitar un conjunto de accesos con aprobación y caducidad | Administración de derechos (paquetes de acceso) |
| Certificar periódicamente quién conserva el acceso | Revisiones de acceso |
| Acceso privilegiado puntual | PIM |

- Los flujos de ciclo de vida dependen de `employeeHireDate` y `employeeLeaveDateTime`: en un entorno híbrido hay que sincronizarlos antes. Para deshabilitar o borrar usuarios sincronizados hace falta el agente de aprovisionamiento.
- Orden de baja: revocar sesiones, deshabilitar, retirar licencias y grupos, borrar pasado un plazo.
- Revisa con regularidad Global, User, Privileged Authentication, Conditional Access y Security Administrator, tanto activos como elegibles.
- **Licencias**: PIM requiere P2. Administración de derechos, revisiones y flujos de ciclo de vida figuran en la página de licencias como Entra ID Governance o Entra Suite, con parte de las funciones en P2. El módulo de formación de ciclo de vida menciona P1 o P2: ante la discrepancia, vale la página de licencias (`https://learn.microsoft.com/entra/id-governance/licensing-fundamentals`).

## Aplicaciones e identidades no humanas

| Identidad | Cuándo |
|-----------|--------|
| Administrada (asignada por sistema o usuario) | Carga en Azure: primera opción, sin secretos |
| Entidad de servicio con credencial federada | Carga fuera de Azure (GitHub, GitLab, Kubernetes). Sujetos seguros: [plataformas-codigo.md](plataformas-codigo.md) |
| Entidad de servicio con certificado | Si no cabe la federación |
| Entidad de servicio con secreto | Último recurso, con caducidad y propietario |
| Usuario como cuenta de servicio | Evitar |

- *Registro de aplicación* es la definición; *aplicación empresarial* es su instancia en el inquilino.
- Limita el consentimiento de usuarios y activa el flujo de consentimiento del administrador.
- Permisos de aplicación equivalentes a administrador: `RoleManagement.ReadWrite.Directory`, `AppRoleAssignment.ReadWrite.All`, `Application.ReadWrite.All`.
- El propietario de una aplicación puede agregarle credenciales y actuar con sus permisos.

### Entra Agent ID (agentes de IA)

- Los agentes se crean desde un *plano* (blueprint) y pueden heredar sus permisos.
- No admiten Global, Privileged Role ni User Administrator, ni roles personalizados, ni grupos con roles asignables.
- Rol de administración: Agent ID Administrator. Cada agente con propietario (técnico) y patrocinador (responsable de negocio).
- Al publicar un agente recibe identidad propia: los permisos RBAC de desarrollo **no** se transfieren.

## Inventario de solo lectura

```powershell
Connect-MgGraph -Scopes 'RoleAssignmentSchedule.Read.Directory','RoleEligibilitySchedule.Read.Directory','Policy.Read.All'
Get-MgRoleManagementDirectoryRoleEligibilityScheduleInstance -All      # elegibles (P2)
Get-MgRoleManagementDirectoryRoleAssignmentScheduleInstance -All       # activas (P2)
Get-MgRoleManagementDirectoryRoleAssignment -All                       # activas, sin P2
Get-MgIdentityConditionalAccessPolicy -All | Select-Object DisplayName, State
```

El usuario que ejecuta necesita Global Reader o Security Reader. Scripts: `Get-EntraRolesPrivilegiados.ps1`, `Get-EntraAccesoCondicional.ps1`, `Test-EntraCoberturaCA.ps1` y `Get-EntraConfiguracionTenant.ps1`.

## Consultas KQL

```kusto
// Autenticación heredada, interactiva y no interactiva
union SigninLogs, AADNonInteractiveUserSignInLogs
| where TimeGenerated > ago(30d)
| where isnotempty(ClientAppUsed) and ClientAppUsed !in ("Browser", "Mobile Apps and Desktop clients")
| summarize Intentos = count(), Correctos = countif(ResultType == "0") by UserPrincipalName, ClientAppUsed

// Cambios en acceso condicional
AuditLogs
| where OperationName has "Conditional Access policy"
| project TimeGenerated, OperationName, InitiatedBy, TargetResources

// Altas en roles
AuditLogs
| where OperationName has "member to role"
| project TimeGenerated, OperationName, InitiatedBy, TargetResources
```

Consultas de detección (difusión, fatiga de MFA, credenciales de aplicaciones): [respuesta-incidentes.md](respuesta-incidentes.md).

Log Analytics registra cada paso de un inicio de sesión: agrupa por `CorrelationId` y toma el último estado.

## Fuentes

- https://learn.microsoft.com/entra/identity/role-based-access-control/best-practices
- https://learn.microsoft.com/entra/identity/role-based-access-control/security-emergency-access
- https://learn.microsoft.com/entra/id-governance/privileged-identity-management/pim-deployment-plan
- https://learn.microsoft.com/entra/identity/conditional-access/plan-conditional-access
- https://learn.microsoft.com/entra/identity/authentication/concept-mandatory-multifactor-authentication
- https://learn.microsoft.com/entra/id-protection/howto-identity-protection-configure-risk-policies
- https://learn.microsoft.com/training/modules/introduction-entra-agent-id/
