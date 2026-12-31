# Firewall de los controladores de dominio

Lista de puertos: [arquitectura.md](arquitectura.md). Aquí, cómo cerrarlos sin romper AD. Es un cambio de Tier 0: pasa por la compuerta de [operacion-plataformas.md](operacion-plataformas.md).

## Por qué en el propio DC

El firewall de red no ve el tráfico dentro de una misma VLAN y no suele distinguir servicios RPC, que comparten el rango 49152-65535. El de Windows sí distingue por servicio. Hacen falta los dos.

## Tres orígenes, tres permisos

Define primero estas listas de direcciones; sin ellas no hay regla útil.

| Origen | Qué necesita |
|--------|--------------|
| **Clientes** (equipos y servidores miembro) | DNS, Kerberos, LDAP y LDAPS, catálogo global, SMB para SYSVOL, hora, asignador RPC y los RPC de inicio de sesión |
| **Administración** (PAW y servidores de salto de Tier 0) | Lo anterior más RDP, WinRM, WMI, registro de eventos, servicios, tareas y firewall remotos |
| **Otros DC** | Replicación de AD y DFSR |

- Lo que permite ejecutar órdenes a distancia (WinRM, WMI, RDP, tareas, servicios) solo desde administración. Tampoco desde otros DC si no hay motivo.
- ADWS (9389) lo usan el módulo de PowerShell y ADAC. Si se limita a administración, dejan de funcionar los scripts de esta skill desde equipos de usuario: suele ser lo deseable.
- WinRM también recibe suscripciones de eventos: tenlo en cuenta si el DC es recolector, algo que conviene evitar.
- Entra Connect, Defender for Identity, copias, monitorización y PAM necesitan reglas propias. Inventaríalos antes.

## Decisiones con trampa

| Decisión | Criterio |
|----------|----------|
| Bloquear la salida | Poco práctico como lista cerrada en un DC: Windows Update y otros servicios salen a través de `svchost`. Filtra Internet en el perímetro o por proxy |
| Reducir el rango dinámico de RPC | No aporta seguridad y puede agotar puertos |
| Puertos RPC fijos | Solo si el firewall de red lo exige, documentado y acordado con redes |
| Combinar con reglas locales | Desactívalo en los DC: así ninguna instalación abre puertos por su cuenta |
| Reglas por nombre visible | Cambian con el idioma: usa grupo, servicio y puerto |

### Puertos fijos, si no queda otra

| Servicio | Dónde (REG_DWORD, en cada DC) | Aplica con |
|----------|------------------------------|------------|
| NTDS | `HKLM\SYSTEM\CurrentControlSet\Services\NTDS\Parameters`, `TCP/IP Port` | Reinicio del equipo |
| Netlogon | `HKLM\SYSTEM\CurrentControlSet\Services\Netlogon\Parameters`, `DCTcpipPort` | Reinicio de Netlogon |
| DFSR | `dfsrdiag StaticRPC /Port:<puerto>` (requiere la característica `DfsMgmt`) | Reinicio de DFSR |

Puertos distintos para NTDS y Netlogon. El evento 5809 de Netlogon avisa de puerto en uso, pero también aparece con un puerto correcto: Microsoft indica que en ese caso se ignora. El 135 sigue siendo necesario.

## Implantación

1. **Medir**: activa el registro de descartes y de conexiones permitidas en un DC, con tamaño suficiente, durante un ciclo de negocio.
2. **Clasificar** orígenes con los tres grupos anteriores. Todo origen que no encaje tiene dueño o se investiga.
3. **GPO nueva** vinculada a la OU Domain Controllers y filtrada a **un** DC que no tenga FSMO.
4. **Probar** desde cada red: inicio de sesión, `gpupdate`, cambio de contraseña, unión al dominio, replicación, herramientas remotas.
5. **Ampliar** DC a DC, vigilando descartes y `repadmin /replsummary`.
6. **Mantener**: revisar la lista de direcciones de administración cada trimestre.

```powershell
# Lectura: estado efectivo por perfil y reglas de entrada activas sin límite de origen
Get-NetFirewallProfile -PolicyStore ActiveStore | Select-Object Name, Enabled, DefaultInboundAction, AllowLocalFirewallRules, LogBlocked, LogMaxSizeKilobytes
Get-NetFirewallRule -PolicyStore ActiveStore -Direction Inbound -Enabled True -Action Allow |
  Where-Object { ($_ | Get-NetFirewallAddressFilter).RemoteAddress -contains 'Any' } |
  Select-Object DisplayName, Group, PolicyStoreSourceType
```

**Reversión**: desvincular la GPO no basta si hay valores de registro o scripts de inicio, porque quedan escritos (tatuado). Prepara el script que los retira, pruébalo en laboratorio y conserva acceso a consola del DC. Nunca lo hagas en todos los DC a la vez.

## Herramienta

[active-directory-firewall](https://github.com/MichaelGrafnetter/active-directory-firewall) (MIT) genera la GPO completa para DC, con guía extensa, informe de ejemplo y script de reversión. Es la referencia comunitaria más detallada. Precauciones: algunos ajustes piden hasta dos reinicios, y bloquear la ejecución por WMI y PsExec rompe el cliente de Configuration Manager en el DC.

## Fuentes

- https://github.com/MichaelGrafnetter/active-directory-firewall
- https://learn.microsoft.com/troubleshoot/windows-server/active-directory/config-firewall-for-ad-domains-and-trusts
- https://learn.microsoft.com/troubleshoot/windows-server/active-directory/restrict-ad-rpc-traffic-to-specific-port
