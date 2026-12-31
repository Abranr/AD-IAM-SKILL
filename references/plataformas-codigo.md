# GitHub, GitLab, Bitbucket y Codeberg vistos desde IAM

Para integrar la plataforma de código con AD o Entra, dar acceso a sus pipelines y retirar accesos en una baja. Datos comprobados el 2026-12-22; las condiciones de plan y las fechas cambian: confírmalas con el proveedor.

## Por qué importa

- Un repositorio cuyo pipeline cambia GPO, DC, Conditional Access o permisos de Graph **es Tier 0**, y también quien puede aprobar o ejecutar ese pipeline.
- Los tokens personales y las claves SSH siguen vivos aunque se deshabilite el usuario en Entra, salvo que la plataforma también lo retire.
- Una cuenta personal del empleado con acceso al código de la empresa queda fuera del ciclo de vida.

## Integrar personas

| Plataforma | Inicio de sesión | Altas y bajas | Condición |
|------------|------------------|---------------|-----------|
| GitHub Enterprise con usuarios administrados (EMU) | OIDC o SAML con Entra | SCIM desde la galería de Entra; grupos a equipos | Es un tipo de empresa que se elige **al crearla** |
| Bitbucket Cloud | SAML mediante *Atlassian Cloud* en la galería | SCIM de la organización de Atlassian | Necesita la suscripción de seguridad de Atlassian (antes Access) y dominio verificado |
| GitLab (nube o propio) | SAML u OIDC | SCIM según edición | Comprobar el plan |
| Forgejo o Gitea propios | LDAP con AD, u OIDC con Entra | Sincronización LDAP; con OIDC, a mano o por API | Software que usa Codeberg |
| Codeberg | Cuenta propia de la persona | Ninguna corporativa conocida | Comunidad de software libre: no es sitio para código interno |

- En Atlassian la correspondencia es por **correo**: resuelve duplicados y cambios de correo antes de activar SCIM, y prueba el SSO obligatorio con un grupo pequeño. Deja un administrador de emergencia fuera de esa directiva.
- El token de SCIM crea y borra usuarios: bóveda, caducidad y aviso.
- Activa en Entra la prevención de eliminaciones accidentales y el correo de cuarentena.

### Forgejo o Gitea con AD

- LDAPS y cuenta de enlace de solo lectura.
- Filtro que exija un grupo y excluya deshabilitados:

```text
(&(objectCategory=person)(memberOf=CN=GG-Codigo-Usuarios,OU=Grupos,DC=contoso,DC=com)(sAMAccountName=%s)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))
```

- `memberOf` no ve grupos anidados. Si los hay, usa `memberOf:1.2.840.113556.1.4.1941:=`.
- El filtro de administradores, a un grupo dedicado; nunca Domain Admins.

## Integrar pipelines sin secretos

Orden: identidad administrada en un ejecutor propio, credencial federada, certificado, secreto.

| Origen | Credencial federada en Entra | Sujeto que conviene |
|--------|------------------------------|---------------------|
| GitHub Actions | Sí | Entorno con aprobación, y formato con identificadores inmutables |
| GitLab CI | Sí | `project_id:...` en lugar de `project_path:...` |
| Terraform Cloud | Sí | Organización, proyecto, espacio y fase |
| Bitbucket Pipelines | **Sin encaje conocido** | Ver abajo |

### El nombre se puede reciclar

Si el sujeto se construye con el **nombre** del repositorio y este se borra, renombra o transfiere, otra persona puede registrar ese nombre y obtener un token que tu tenant acepta. Se corrige usando identificadores que no se reutilizan.

| Plataforma | Con nombre | Con identificador |
|------------|------------|-------------------|
| GitHub | `repo:contoso/infra:ref:refs/heads/main` | `repo:contoso@123456/infra@456789:ref:refs/heads/main` |
| GitLab | `project_path:contoso/infra:ref_type:branch:ref:main` | `project_id:57382910:ref_type:branch:ref:main` |

**GitHub.com, desde el 2026-07-15**: los repositorios nuevos, **renombrados o transferidos** emiten el formato con identificadores. Los demás no cambian hasta que se active. Consecuencias:

- Renombrar o transferir un repositorio puede romper su despliegue: la credencial con el sujeto antiguo deja de coincidir (`AADSTS700213` o parecido).
- Antes de renombrar o activar: consulta el sujeto nuevo en la vista previa de OIDC, crea la segunda credencial, cambia, comprueba y borra la antigua.
- GitHub Enterprise Server no cambia.

Las credenciales federadas **flexibles** (versión preliminar) admiten comodines, solo para GitHub, GitLab y Terraform Cloud, y en GitHub y GitLab exigen además un identificador inmutable:

```text
claims['sub'] matches 'repo:contoso/infra:ref:refs/heads/*' and claims['repository_id'] eq '456789'
```

### Bitbucket Pipelines y Azure

Bitbucket emite tokens OIDC (`oidc: true` en el paso), pero su sujeto cambia en cada ejecución. La credencial normal de Entra exige coincidencia exacta y la flexible no incluye a Bitbucket. La petición a Atlassian (BCLOUD-22206) sigue abierta. Por eso:

1. Ejecutor propio en Azure con identidad administrada, dedicado a ese repositorio.
2. Si no es posible, certificado con caducidad corta, guardado como variable protegida del entorno de despliegue.
3. Secreto solo como excepción registrada.

### Reglas para cualquiera

- Una identidad por repositorio y entorno, con el rol más pequeño sobre el recurso concreto.
- Producción exige aprobación de otra persona y rama protegida.
- No confíes en el sujeto `pull_request` para nada que escriba.
- Acciones y *pipes* de terceros fijados por hash, no por etiqueta.
- Ejecutores propios efímeros y sin compartir entre niveles. Nunca en un DC.

Revisión: `Get-EntraCredencialesFederadas.ps1` lista las de los registros de aplicación y señala las que dependen de un nombre. Las de identidades administradas se consultan aparte:

```azurecli
az identity list --query "[].{n:name,g:resourceGroup}" -o tsv | while read n g; do az identity federated-credential list --identity-name "$n" --resource-group "$g" -o table </dev/null; done
```

## Contraseñas de aplicación de Bitbucket

Ya no funcionan: Atlassian impidió crearlas desde el 2025-09-09, hizo cortes desde el 2026-06-09 y anunció su retirada total para el 2026-07-28. Una integración que falle con 401 desde entonces suele ser esto.

| Uso | Sustituto |
|-----|-----------|
| Persona | Token de API con ámbitos y caducidad |
| Integración o script | Token de acceso de repositorio, proyecto o espacio, no ligado a una persona |
| Despliegue a la nube | OIDC donde el destino lo admita |

## Baja de una persona

1. Entra: deshabilitar y revocar sesiones (`Invoke-IAMBaja.ps1`).
2. Comprobar que SCIM la desactivó; si no hay SCIM, retirarla a mano.
3. Revocar tokens personales, claves SSH y GPG, y autorizaciones OAuth.
4. Rotar los secretos que podía leer: variables de pipeline, claves de despliegue, webhooks.
5. Reasignar repositorios, aprobaciones obligatorias y pipelines programados a su nombre.
6. Buscar copias y bifurcaciones en su cuenta personal.

## Secretos en el repositorio

- Un secreto subido está comprometido: **rótalo primero**, después limpia el historial. Borrar el archivo no basta.
- Activa el escaneo con bloqueo al subir.
- No subas exportaciones de esta skill (línea base, informes, DN, SID) a un repositorio público.

## Proyectos de AD fuera de GitHub

| Sitio | Resultado de la revisión |
|-------|--------------------------|
| Codeberg | [FreeIPA](https://codeberg.org/freeipa/freeipa) tiene aquí su repositorio de trabajo: ver [alternativas-codigo-abierto.md](alternativas-codigo-abierto.md). Nada propio de AD o Entra con uso apreciable |
| Bitbucket | Ninguno útil. No ofrece catálogo público ni estrellas; lo encontrado es antiguo |
| GitLab | Solo Canaille |

Cuidado con las copias: en Codeberg hay réplicas de proyectos de GitHub hechas por terceros (lldap, Kanidm) y también activadores ilegales de Windows. Descarga siempre del sitio que cite el propio proyecto.

## Fuentes

- https://learn.microsoft.com/entra/identity/saas-apps/atlassian-cloud-provisioning-tutorial
- https://learn.microsoft.com/entra/identity/saas-apps/github-enterprise-managed-user-oidc-provisioning-tutorial
- https://learn.microsoft.com/entra/workload-id/workload-identities-federated-credential-mutable-subjects
- https://learn.microsoft.com/entra/workload-id/workload-identities-flexible-federated-identity-credentials
- https://github.blog/changelog/2026-04-23-immutable-subject-claims-for-github-actions-oidc-tokens/
- https://jira.atlassian.com/browse/BCLOUD-22206
- https://support.atlassian.com/bitbucket-cloud/docs/integrate-pipelines-with-resource-servers-using-oidc
- https://forgejo.org/docs/latest/admin/setup/authentication/
