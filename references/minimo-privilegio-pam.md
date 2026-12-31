# Mínimo privilegio y coordinación con PAM

Funciones 4 y 12.

## Buscar oportunidades

| Dónde | Qué buscar | Cómo |
|-------|------------|------|
| Grupos privilegiados de AD | Miembros sin uso, servicios, anidamientos | `Get-ADGruposPrivilegiados` |
| Delegaciones en OU | Control total o escritura a grupos amplios | `Get-ADDelegaciones` |
| Raíz del dominio | Replicación de secretos | `Get-ADPermisosDCSync` |
| Roles de Entra | Permanentes, sincronizados, demasiado amplios | `Get-EntraRolesPrivilegiados` |
| Aplicaciones | Permisos de Graph excesivos, sin propietario | `Get-EntraAplicacionesRiesgo` |
| Administradores locales | Grupos amplios en servidores | GPO de grupos restringidos, LAPS |
| Azure | Owner o Contributor en la suscripción | Revisiones de PIM |

## Reducir sin romper

1. **Entender la tarea**, no el grupo: qué hace esa persona con el privilegio.
2. **Buscar el rol menor**: delegación en una OU, rol integrado más específico, unidad administrativa.
3. **Dar lo nuevo y convivir** un ciclo de trabajo completo.
4. **Retirar lo anterior** con reversión preparada y ventana acordada.
5. **Corregir el rastro**: `adminCount` y herencia, ver AdminSDHolder en [seguridad-tier0.md](seguridad-tier0.md).

| En lugar de | Usar |
|-------------|------|
| Domain Admins para restablecer contraseñas | Delegación en la OU de usuarios |
| Domain Admins para administrar servidores | Grupo de administradores por GPO, Tier 1 |
| Account Operators | Delegación concreta sobre una OU |
| Domain Admins para copias o monitorización | Cuenta con derechos específicos, tratada como Tier 0 si respalda DC |
| Global Administrator | User, Application, Conditional Access o Hybrid Identity Administrator |
| Permiso de aplicación `Directory.ReadWrite.All` | Permisos concretos por recurso |

Prioridad: camino corto a Tier 0, después alcance, después facilidad. Para cada caso entrega: identidad, privilegio actual, tarea real, alternativa, riesgo de retirarlo y responsable.

## Privilegio temporal

| Entorno | Mecanismo |
|---------|-----------|
| Entra ID y Azure | PIM: elegible, aprobación, duración |
| Grupos | PIM para grupos |
| AD local | Pertenencia con caducidad, o elevación desde la herramienta PAM |

Pertenencia con caducidad en AD:

```powershell
Get-ADOptionalFeature -Filter "Name -like 'Privileged*'" | Select-Object Name, EnabledScopes
# Habilitar es IRREVERSIBLE y de todo el bosque (nivel 2016): decisión aparte
Add-ADGroupMember -Identity 'GG-Admins-T1' -Members adm.ana -MemberTimeToLive (New-TimeSpan -Hours 4)
Get-ADGroup 'GG-Admins-T1' -Property member -ShowMemberTimeToLive
```

## Trabajar con el equipo de PAM

| Actividad | IAM | PAM | Dueño del sistema | Seguridad |
|-----------|-----|-----|-------------------|-----------|
| Inventario de cuentas privilegiadas | R | C | C | I |
| Clasificación por tier | R | C | C | A |
| Incorporar la cuenta a la bóveda | C | R | A | I |
| Rotación y grabación de sesiones | I | R | C | I |
| Alta y baja de administradores | R | C | A | I |
| Certificación de accesos a la bóveda | C | R | A | C |
| Cuentas de emergencia | R | C | I | A |
| Respuesta ante abuso | C | C | I | R |

R ejecuta, A responde, C se consulta, I se informa. Es una propuesta: ajústala a la organización.

### Qué va a la bóveda

| Tipo | Tratamiento |
|------|-------------|
| Administradores nominales de Tier 0 y 1 | Sesión mediada y grabada, sin conocer la contraseña si es viable |
| Administrador integrado del dominio (RID 500) | Bóveda, uso de emergencia, alerta en cada inicio |
| Administrador local | LAPS; bóveda solo si LAPS no llega |
| DSRM | LAPS en DC compatibles, o bóveda |
| Cuenta de servicio tradicional | Rotación con dependencias descubiertas; mejor migrar a gMSA |
| gMSA y dMSA | **No** van a la bóveda: AD rota su contraseña |
| krbtgt | **No** se rota desde PAM: procedimiento propio |
| Emergencia de Entra | Fuera de la dependencia de PAM: si la bóveda usa Entra para entrar, no sirve cuando Entra falla |
| Cuentas de PAM y su servidor | Tier 0 |

### Incorporar una cuenta

1. Descubrir usos: servicios, tareas, scripts, SPN, conexiones guardadas.
2. Asignar propietario y tier.
3. Probar la rotación en una cuenta de menor impacto.
4. Rotar en ventana y vigilar 4625, 4740 y 4771.
5. Restringir el inicio de sesión al origen de PAM.
6. Alertar si se usa fuera de ese origen.

### Vocabulario por fabricante

Para leer la documentación correcta y hablar con el equipo de PAM. Términos comprobados en diciembre de 2026 con documentación pública (Delinea directa; CyberArk a través de guías de clientes e integradores). Confirma los de tu versión.

| Concepto | CyberArk PAM | Delinea Secret Server |
|----------|--------------|------------------------|
| Contenedor con permisos | Safe | Folder |
| Tipo de cuenta y reglas | Platform, bajo Master Policy | Secret Template y Secret Policy |
| Rotación | CPM | Remote Password Changing |
| Comprobar que la contraseña sirve | Verify, Reconcile | Heartbeat |
| Sesión mediada | PSM | Launcher y grabación de sesión |
| Alcance a redes separadas | CPM y PSM por ubicación | Distributed Engine |

En cualquiera de ellos: sin cuenta de reconciliación, una rotación fallida deja la cuenta inaccesible.

Controles cruzados: cuenta privilegiada en AD o Entra que no está en la bóveda; cuenta en la bóveda sin propietario activo; uso privilegiado sin sesión PAM correspondiente.

## Fuentes

- https://learn.microsoft.com/windows-server/identity/ad-ds/plan/security-best-practices/implementing-least-privilege-administrative-models
- https://learn.microsoft.com/entra/id-governance/privileged-identity-management/concept-pim-for-groups
- https://learn.microsoft.com/powershell/module/activedirectory/add-adgroupmember
