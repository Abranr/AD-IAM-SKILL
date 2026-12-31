# Azure RBAC, identidades administradas y acceso a cargas de IA

Para dar, revisar o retirar acceso a recursos de Azure. Verificado en Learn el 2026-12-22. Inventario: `Get-AzureRbacPrivilegios.ps1`.

## Dos sistemas de roles distintos

| | Roles de Entra | Roles de Azure (RBAC) |
|--|----------------|------------------------|
| Gobiernan | Usuarios, grupos, aplicaciones, directivas | Suscripciones y recursos |
| Ámbito | Tenant, unidad administrativa, objeto | Raíz > grupo de administración > suscripción > grupo de recursos > recurso |
| Máximo | Global Administrator | Owner |

Se cruzan en un punto: un Global Administrator puede activar *Administración del acceso para los recursos de Azure* y recibe **User Access Administrator en la raíz (`/`)**, es decir, en todas las suscripciones.

- Es por usuario, no un ajuste del tenant. Desactivar su rol en PIM **no** lo retira: primero hay que ponerlo en *No*.
- Detectar: aviso en Entra ID > Propiedades; registro de auditoría con servicio *Azure RBAC (Elevated Access)*; plantilla de Sentinel *Azure RBAC (Elevate Access)*.
- Retirar: el propio usuario con el conmutador, u otro administrador elevado desde *Manage elevated access users* si ya está disponible en el tenant.

## Roles con privilegios

| Rol | Identificador | Riesgo |
|-----|---------------|--------|
| Owner | `8e3af657-a8ff-443c-a75c-2fe8c4bcb635` | Todo, incluido repartir acceso |
| User Access Administrator | `18d7d88d-d35e-4fb5-a5c3-7773c20a72d9` | Puede darse Owner |
| Role Based Access Control Administrator | `f58310d9-a9f6-439a-9e8d-f62e7b41a168` | Igual, salvo que lleve condición |
| Contributor | `b24988ac-6180-42a0-ab88-20f7382dd24c` | Ejecuta código donde haya identidades administradas |
| Reservations Administrator | `a8889054-8d42-49c9-bc1c-52486c10e7cd` | Reservas de todo el tenant |

En scripts usa el **identificador**, no el nombre: el nombre puede cambiar.

## Reglas

1. Como máximo **3 propietarios** por suscripción.
2. Asigna a grupos, no a personas; las de privilegio, elegibles en PIM.
3. Ámbito más pequeño que sirva. Rol de función antes que Contributor.
4. A quien deba repartir acceso, *Role Based Access Control Administrator* **con condición** que limite qué roles y a quién.
5. Roles personalizados sin comodín `*`: concedería también las acciones que se creen después.
6. Plano de control y plano de datos son distintos: Owner no siempre lee los datos (`DataActions`), y quien puede listar claves los lee sin rol de datos. Deshabilita las claves compartidas donde se pueda.
7. Retira las asignaciones huérfanas (`ObjectType` = `Unknown`): no se borran solas y consumen cupo.

```powershell
Get-AzRoleAssignment | Where-Object ObjectType -eq 'Unknown'          # huerfanas
Get-AzRoleAssignment -Scope '/' | Where-Object Scope -eq '/'          # acceso elevado
```

## Identidades administradas

| | Asignada por el sistema | Asignada por el usuario |
|--|------------------------|-------------------------|
| Vida | La del recurso | Independiente: hay que borrarla |
| Conviene | Auditar qué recurso concreto actuó | **La mayoría de casos**: réplicas, muchos recursos, permisos listos antes del despliegue |

- Quien puede **ejecutar código** en el recurso tiene los permisos de su identidad. Quien puede **asignarla** a otro recurso, también. Por eso Contributor sobre una máquina virtual equivale a los permisos de su identidad.
- Los tokens se guardan unas 24 horas: un cambio de grupo o rol tarda horas y no se puede forzar. En una baja urgente, quita la asignación **y** la identidad del recurso.
- Asigna el rol a la identidad directamente, no por grupo, si necesitas que los cambios se noten antes.
- Fuera de Azure (GitHub, otras nubes): federación en lugar de secreto. Ver [plataformas-codigo](plataformas-codigo.md).

## Key Vault

Usa el modelo de permisos **Azure RBAC**, no las directivas de acceso: con estas, quien tenga Contributor puede concederse lectura de secretos. Un almacén por aplicación y entorno, protección contra purga y diagnóstico enviado al SIEM.

## Cargas de IA (Microsoft Foundry)

| Quién | Rol | Ámbito |
|-------|-----|--------|
| Responsable de plataforma | Foundry Account Owner | Recurso Foundry |
| Jefe de equipo | Foundry Project Manager | Recurso Foundry |
| Desarrollador | Foundry User, más Reader en el recurso | Proyecto |
| Identidad administrada del proyecto | Foundry User | Recurso Foundry |
| Quien solo llama a un agente | Foundry Agent Consumer (`eed3b665-ab3a-47b6-8f48-c9382fb1dad6`) | Proyecto o agente |

- Owner y Contributor **no** dan acceso a los datos ni a los agentes; no los uses como atajo.
- Con clave de API no hay roles: acceso total. Exige autenticación de Entra y restringe `listkeys`.
- El ámbito de agente no aísla los archivos del proyecto: separa en proyectos lo que no deba mezclarse.
- Evita *Azure AI Developer* y los roles *Cognitive Services …* para este uso.
- Identidad propia del agente y su responsable: Entra Agent ID, en [entra-id](entra-id.md).

## Revisión trimestral

- [ ] Nadie con acceso en la raíz.
- [ ] 3 propietarios o menos por suscripción; ninguno invitado.
- [ ] Aplicaciones con Owner o User Access Administrator justificadas.
- [ ] Sin asignaciones huérfanas.
- [ ] Elegibles de PIM revisadas aparte: el script no las muestra.

## Fuentes

- [Prácticas recomendadas de RBAC](https://learn.microsoft.com/azure/role-based-access-control/best-practices)
- [Roles con privilegios](https://learn.microsoft.com/azure/role-based-access-control/built-in-roles/privileged)
- [Elevar el acceso](https://learn.microsoft.com/azure/role-based-access-control/elevate-access-global-admin)
- [Identidades administradas](https://learn.microsoft.com/entra/identity/managed-identities-azure-resources/managed-identity-best-practice-recommendations)
- [RBAC en Foundry](https://learn.microsoft.com/azure/ai-foundry/concepts/rbac-azure-ai-foundry)
