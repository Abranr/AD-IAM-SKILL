# Diagnóstico avanzado de GPO

Para la lista rápida, ver "GPO que no se aplica" en [troubleshooting.md](troubleshooting.md). Usa esta referencia cuando el resultado es incoherente entre equipos o DC, o cuando la GPO figura como aplicada y no surte efecto.

## Dónde puede romperse

Cada GPO tiene dos mitades que se replican **por separado**:

| Parte | Ubicación | Replicación |
|-------|-----------|-------------|
| GPC | `CN={GUID},CN=Policies,CN=System,<dominio>` en AD | AD DS |
| GPT | `\\<dominio>\SYSVOL\<dominio>\Policies\{GUID}` | DFSR |

Cadena completa: vínculo, ámbito y filtros, GPC, GPT, extensión del cliente (CSE), valor efectivo, comportamiento de la aplicación. Busca el **primer** eslabón sin evidencia; una GPO "aplicada" en `gpresult` no demuestra los tres últimos.

| GPC | GPT | Lo que ve el cliente |
|-----|-----|----------------------|
| Presente | Ausente | Encuentra la GPO y falla al leer SYSVOL |
| Nuevo | Antiguo | Aplica configuración vieja |
| Antiguo | Nuevo | Puede no ejecutar la extensión |
| Bien en un DC | Desfasado en otro | Varía según el DC elegido |

## Procedimiento

1. Anota equipo, usuario, hora, ámbito (equipo o usuario) y **DC utilizado** antes de forzar nada.
2. Localiza el error en el registro System y copia su `ActivityID`. Equipo y usuario tienen identificadores distintos.
3. Reconstruye ese procesamiento:

```powershell
$id = '{11111111-2222-3333-4444-555555555555}'
Get-WinEvent -LogName 'Microsoft-Windows-GroupPolicy/Operational' -FilterXPath "*[System/Correlation/@ActivityID='$id']" |
  Sort-Object TimeCreated | Select-Object TimeCreated, Id, LevelDisplayName, Message
```

4. Compara versiones por DC con `Compare-GPOVersiones.ps1`, o para una sola:

```powershell
repadmin /showobjmeta DC02 "CN={GUID},CN=Policies,CN=System,DC=contoso,DC=com"
dfsrdiag backlog /rgname:"Domain System Volume" /rfname:"SYSVOL Share" /smem:DC01 /rmem:DC02
```

El backlog es **direccional**: cero de DC01 a DC02 no dice nada del sentido contrario ni del contenido.

5. Comprueba el valor efectivo con la herramienta del subsistema (`auditpol`, `secedit`, registro, `Get-SmbServerConfiguration`), no solo con RSoP.

## Eventos

| Id | Registro | Significado |
|----|----------|-------------|
| 4000 / 8000, 4001 / 8001 | Operational | Inicio y fin: arranque del equipo, inicio de sesión |
| 4004 / 8004, 4005 / 8005 | Operational | Inicio y fin manual: equipo, usuario |
| 5308 | Operational | DC elegido |
| 5312 / 5313 | Operational | GPO aplicables / filtradas, con motivo |
| 4016, 5016 | Operational | Extensión: inicio y fin correcto |
| 6016, 7016 | Operational | Extensión con advertencia o error |
| 1129 | System | Sin conexión con un DC |
| 1097 | System | No determina la cuenta de equipo: hora o canal seguro |
| 4098 | Application | Un elemento de preferencias falló, con su código |
| 1202 | Application (SceCli) | Seguridad aplicada con advertencias |
| 1006 | System | Fallo de autenticación LDAP |
| 1030 | System | No obtiene la lista de GPO |
| 1058 | System | No lee la GPT en SYSVOL |

Códigos frecuentes: 5 acceso denegado, 3 ruta no encontrada, 53 red no encontrada, 81 LDAP no disponible, 258 tiempo agotado.

## Vínculos en bruto

`gPLink`: el elemento de más a la izquierda es el orden 1, el de mayor precedencia en ese nivel. Opción `0` habilitado, `1` deshabilitado, `2` Enforced, `3` deshabilitado (gana la deshabilitación). `gPOptions = 1` bloquea la herencia no Enforced. Solo para leer: los cambios se hacen con GPMC o cmdlets.

## Particularidades por tipo

| Tipo | Ten en cuenta |
|------|---------------|
| Preferencias | Cada elemento tiene su propio filtro y acción; revisa "Aplicar una vez" |
| Instalación de software | Solo en primer plano (arranque o inicio de sesión) |
| Scripts | La directiva puede ir bien y el script fallar |
| Seguridad | Comparar con `secedit` y `auditpol` |

Traza detallada solo si hace falta: `GPSvcDebugLevel = 0x30002` en `HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Diagnostics`, archivo `%windir%\debug\usermode\gpsvc.log`. Retírala al terminar.

## Endurecimiento de Server 2025 que parece un fallo de GPO

Prueba tres cosas por separado: la GPO llega, el valor es efectivo y la dependencia lo soporta.

| Síntoma tras el cambio | Causa probable |
|------------------------|----------------|
| Falla una aplicación LDAP | Firma o channel binding: eventos 2889 y 3039 con `16 LDAP Interface Events` en 2 |
| `0xE` en 4768 o 4769 | Cuenta o equipo sin AES |
| Portal antiguo no cambia contraseñas | Métodos SAM RPC heredados bloqueados |
| Aplicación que usa el nombre corto del dominio | Localización de DC por NetBIOS bloqueada: usar el nombre DNS |

La firma LDAP es un control del DC, sin lista de excepciones por cliente: relajar un DC lo relaja para todos. OSConfig y GPO no deben gestionar el mismo valor, porque OSConfig corrige la desviación una y otra vez.

## No hagas esto

- Editar `GPT.ini`, `Registry.pol` o `gPLink` a mano.
- Copiar carpetas de GPT entre DC.
- Compartir SYSVOL manualmente o cambiar `SysvolReady`.
- Usar `dcgpofix` para una GPO que no sea una de las dos predeterminadas.
- Sincronización autoritativa de SYSVOL como primer intento.

## Fuentes

- https://learn.microsoft.com/training/modules/advanced-group-policy-troubleshooting/
- https://learn.microsoft.com/troubleshoot/windows-server/group-policy/applying-group-policy-troubleshooting-guidance
