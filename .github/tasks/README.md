# Tasks

1. `hyperion-bootstrap.yml`
- Objetivo: bootstrap base del entorno Hyperion.
- Que hace: prepara los componentes iniciales requeridos para levantar la infraestructura objetivo.
- Resultado esperado: Hyperion queda listo para continuar con aprovisionamiento y despliegues del stack principal.

2. `lxc-auth-bootstrap.yml`
- Objetivo: dejar operativo el LXC de autenticacion.
- Que hace:
	- instala Docker en el host remoto (si no existe).
	- prepara runtime necesario para Authentik.
	- sincroniza compose y `.env`.
	- despliega el stack de Authentik.
- Resultado esperado: servicios de Authentik levantados y accesibles en el LXC `auth`.

3. `pihole-dns-sync.yml`
- Objetivo: mantener los registros DNS locales de Pi-hole declarados en `pihole/records.yaml`.
- Que hace:
	- valida el archivo (nombres, IPs, destinos de CNAME y ciclos).
	- genera los arrays `dns.hosts` y `dns.cnameRecords`, y un `local=/<dominio>/` por dominio en `misc.dnsmasq_lines`.
	- compara contra Pi-hole por SSH (`diff`) y los reemplaza completos (`apply`).
- Resultado esperado: Pi-hole contiene exactamente los registros del archivo; lo creado a mano en la UI se elimina.

4. `lxc-compose-deploy.yml`
- Objetivo: bootstrap y deploy de un stack compose en un LXC (`lxc-core`, `lxc-apps`).
- Que hace:
	- instala Docker en el host remoto (si no existe).
	- reemplaza `<RUNTIME_PATH>/compose` con `docker/compose/lxc-<name>/` y escribe el `.env` si se le pasa.
	- ejecuta `docker compose pull` y `docker compose up -d --remove-orphans`.
- Resultado esperado: el host corre exactamente los servicios de su `compose.yaml`; lo que se borra del archivo se detiene.
