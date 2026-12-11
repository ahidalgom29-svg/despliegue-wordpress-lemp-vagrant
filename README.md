# Despliegue automatizado y bastinado de WordPress sobre pila LEMP con Vagrant

**Alumno:** Ángel Hidalgo Morales  
**Módulo:** Implantación de Aplicaciones Web (2.º ASIR)  
**Centro:** IES Albarregas  
**Fecha:** 11 de diciembre de 2026  
**Vídeo demostrativo (Screencast):** [Ver vídeo del funcionamiento en Google Drive](https://drive.google.com/file/d/1IR3dXQLbhB_fHpiKAW-N7DhO0IXWLt44/view?usp=drive_link)

---

## Índice

1. [Introducción](#1-introducción)
2. [Estructura del repositorio y gestión de variables](#2-estructura-del-repositorio-y-gestión-de-variables)
3. [Explicación paso a paso de la configuración y los scripts](#3-explicación-paso-a-paso-de-la-configuración-y-los-scripts)
   - [3.1. Máquina virtual y red (`Vagrantfile`)](#31-máquina-virtual-y-red-vagrantfile)
   - [3.2. Instalación de la pila LEMP (`provision/lemp.sh`)](#32-instalación-de-la-pila-lemp-provisionlempsh)
   - [3.3. Despliegue de WordPress con WP-CLI (`provision/wordpress.sh`)](#33-despliegue-de-wordpress-con-wp-cli-provisionwordpresssh)
   - [3.4. Configuración de HTTPS y HTTP/2 (`provision/https.sh`)](#34-configuración-de-https-y-http2-provisionhttpssh)
   - [3.5. Bastinado del servidor y WordPress (`provision/security.sh`)](#35-bastinado-del-servidor-y-wordpress-provisionsecuritysh)
4. [Informe de auditoría con WPScan](#4-informe-de-auditoría-con-wpscan)
5. [Problemas encontrados y cómo se resolvieron](#5-problemas-encontrados-y-cómo-se-resolvieron)
6. [Bibliografía](#6-bibliografía)

---

## 1. Introducción

En esta práctica he automatizado por completo el despliegue de **WordPress** sobre una pila **LEMP** (Linux, Nginx, MariaDB y PHP-FPM) utilizando **Vagrant** y **VirtualBox**, de modo que al ejecutar `vagrant up` la aplicación quede instalada, configurada y asegurada sin tener que realizar pasos manuales dentro del sistema ni en el instalador web.

Además de dejar la web operativa por **HTTPS** con certificado autofirmado y soporte **HTTP/2**, he aplicado varias medidas de refuerzo (*hardening*) sobre Nginx y WordPress, verificando su eficacia mediante dos auditorías con **WPScan** (una previa y otra posterior al bastinado).

### Características de la infraestructura

* **Virtualización:** VirtualBox gestionado desde Vagrant.
* **Sistema operativo:** Debian 12 Bookworm (`debian/bookworm64`), con el nombre de host `lempAngel`.
* **Mapeo de puertos:**
  * Puerto `8080` del equipo anfitrión $\rightarrow$ Puerto `80` de la máquina virtual (HTTP).
  * Puerto `8443` del equipo anfitrión $\rightarrow$ Puerto `443` de la máquina virtual (HTTPS).
* **Software instalado:** Nginx, PHP 8.2-FPM con las extensiones necesarias para WordPress, MariaDB 10.11 (escuchando únicamente en `127.0.0.1`), WP-CLI y WordPress en español.

---

## 2. Estructura del repositorio y gestión de variables

He organizado el proyecto separando la definición de la máquina virtual, los scripts de aprovisionamiento por bloques funcionales y las capturas de verificación:

```text
.
├── Vagrantfile
├── .env.example
├── .gitignore
├── README.md
├── img/
│   ├── Error_vagrantup.PNG
│   ├── hardening_y_subida.PNG
│   ├── https_http2.PNG
│   ├── permisos_wpcli.PNG
│   ├── servicios_puertos.PNG
│   ├── vagrant_up_ok.PNG
│   ├── wpscan_antes.PNG
│   └── wpscan_despues.PNG
└── provision/
    ├── lemp.sh
    ├── wordpress.sh
    ├── https.sh
    └── security.sh
```

Para evitar subir contraseñas reales al repositorio de GitHub, todas las credenciales y parámetros del sitio se cargan desde un fichero `.env` que está ignorado en `.gitignore`. En el repositorio se incluye únicamente `.env.example` con valores de ejemplo:

```env
# Base de datos MariaDB
DB_NAME=wordpress
DB_USER=wp_user
DB_PASS=ClaveEjemploDB123!
DB_ROOT_PASS=ClaveEjemploRoot123!

# Configuración de WordPress
WP_URL=https://localhost:8443
WP_TITLE="Portal Web de Ángel Hidalgo"
WP_ADMIN_USER=angel_gestor
WP_ADMIN_PASS=ClaveEjemploAdmin123!
WP_ADMIN_EMAIL=angel@ejemplo.local

# Usuarios con distintos roles
WP_EDITOR_USER=editor_usu
WP_EDITOR_PASS=ClaveEjemploEditor123!
WP_AUTHOR_USER=autor_usu
WP_AUTHOR_PASS=ClaveEjemploAutor123!
WP_CONTRIB_USER=colaborador_usu
WP_CONTRIB_PASS=ClaveEjemploColab123!
```

---

## 3. Explicación paso a paso de la configuración y los scripts

### 3.1. Máquina virtual y red (`Vagrantfile`)

En el `Vagrantfile` he definido la caja oficial `debian/bookworm64`, le he asignado el nombre `lempAngel`, 2 GB de RAM y 2 núcleos de CPU para que PHP-FPM y MariaDB trabajen con soltura, y he configurado el reenvío de puertos (`8080` a `80` y `8443` a `443`). Al final del archivo se encadenan los cuatro scripts de aprovisionamiento en orden:

```ruby
Vagrant.configure("2") do |config|
  config.vm.box = "debian/bookworm64"
  config.vm.hostname = "lempAngel"

  config.vm.network "forwarded_port", guest: 80, host: 8080, auto_correct: true
  config.vm.network "forwarded_port", guest: 443, host: 8443, auto_correct: true

  config.vm.provider "virtualbox" do |vb|
    vb.name = "lempAngel"
    vb.memory = "2048"
    vb.cpus = 2
  end

  config.vm.provision "shell", path: "provision/lemp.sh"
  config.vm.provision "shell", path: "provision/wordpress.sh"
  config.vm.provision "shell", path: "provision/https.sh"
  config.vm.provision "shell", path: "provision/security.sh"
end
```

![Levantamiento de la máquina con vagrant up](img/vagrant_up_ok.PNG)

### 3.2. Instalación de la pila LEMP (`provision/lemp.sh`)

Este script actualiza los paquetes de Debian e instala de forma desatendida Nginx, MariaDB y PHP 8.2-FPM junto con las extensiones que necesita WordPress (`php-mysql`, `php-curl`, `php-gd`, `php-mbstring`, `php-xml`, `php-xmlrpc`, `php-soap`, `php-intl` y `php-zip`).

Dentro de este mismo script he dejado configurados tres puntos importantes:

* **MariaDB solo en local:** En `/etc/mysql/mariadb.conf.d/50-server.cnf` he fijado `bind-address = 127.0.0.1` para que el gestor de base de datos no acepte conexiones externas, solo desde la propia máquina.
* **Base de datos y usuario propio:** Se crean la base de datos `wordpress` y el usuario definido en `.env` con permisos únicamente sobre esa base de datos, además de limpiar usuarios anónimos y bases de datos de prueba.
* **Subida de archivos de 64 MB:** He modificado `upload_max_filesize = 64M` y `post_max_size = 64M` en `/etc/php/8.2/fpm/php.ini`, acompañándolo de `client_max_body_size 64M;` en la configuración de Nginx.

![Estado de los servicios LEMP y puertos en escucha](img/servicios_puertos.PNG)

### 3.3. Despliegue de WordPress con WP-CLI (`provision/wordpress.sh`)

Para no tener que completar la instalación desde el navegador, el script descarga **WP-CLI** en `/usr/local/bin/wp` y automatiza todo el montaje en `/var/www/wordpress`:

1. Descarga WordPress en español (`--locale=es_ES`) y crea `wp-config.php` con sus claves de seguridad aleatorias.
2. Lanza `wp core install` con el título `Portal Web de Ángel Hidalgo`, la URL `https://localhost:8443` y el administrador `angel_gestor` (evitando el usuario `admin`).
3. Configura la zona horaria en `Europe/Madrid` y cambia los enlaces permanentes a `/%postname%/`.
4. Instala y activa el tema **Astra** y los plugins **Yoast SEO** y **Limit Login Attempts Reloaded**.
5. Crea tres usuarios adicionales con los roles de **editor** (`editor_usu`), **autor** (`autor_usu`) y **colaborador** (`colaborador_usu`), junto con una página y dos entradas de ejemplo.
6. Asigna la propiedad de toda la carpeta a `www-data:www-data` y aplica los permisos requeridos: `755` en directorios, `644` en ficheros y `640` en `wp-config.php`.

![Permisos de WordPress y listado de usuarios con WP-CLI](img/permisos_wpcli.PNG)

### 3.4. Configuración de HTTPS y HTTP/2 (`provision/https.sh`)

En este paso se genera mediante `openssl` un certificado autofirmado válido para `localhost`, añadiendo la extensión **SAN** (`subjectAltName=DNS:localhost,IP:127.0.0.1`) para que el navegador reconozca correctamente el nombre del servidor.

En el bloque de configuración de Nginx (`/etc/nginx/sites-available/wordpress`):

* Todo el tráfico que entra por HTTP (puerto `80`) se redirige con un código `301` hacia `https://localhost:8443$request_uri`, manteniendo el puerto mapeado del anfitrión.
* El servidor seguro escucha en `443 ssl http2`, dejando activo el protocolo **HTTP/2** (`h2`).
* En `wp-config.php` se habilita `FORCE_SSL_ADMIN` y se fuerza HTTPS en las URLs del sitio para que no haya avisos de contenido mixto al cargar estilos, imágenes o el panel de administración.

![Comprobación de HTTPS, certificado SAN y protocolo HTTP/2](img/https_http2.PNG)

### 3.5. Bastinado del servidor y WordPress (`provision/security.sh`)

Una vez comprobado el estado inicial con WPScan, este script aplica las medidas de seguridad para reducir la superficie de exposición:

* **Ocultar versiones:** Se activa `server_tokens off;` en Nginx para que las cabeceras HTTP no muestren la versión de Nginx, y se elimina la etiqueta `generator` de WordPress para ocultar su número de versión en el código fuente.
* **Bloquear el editor de archivos:** Se añade `define('DISALLOW_FILE_EDIT', true);` en `wp-config.php`, haciendo que desaparezca el editor de temas y plugins desde `/wp-admin`.
* **Borrar archivos informativos:** Se eliminan `/var/www/wordpress/readme.html` y `/var/www/wordpress/license.txt` para que devuelvan un error `404` si alguien intenta consultarlos.
* **Protección de rutas sensibles en Nginx:** Se deniega el acceso HTTP a ficheros ocultos (`.env`, `.htaccess`), a `wp-config.php` y a la ejecución de scripts `.php` dentro de `wp-content/uploads`.
* **Control de intentos de acceso:** El plugin *Limit Login Attempts Reloaded* bloquea temporalmente las direcciones IP tras varios intentos fallidos de inicio de sesión.

![Comprobación del editor deshabilitado y subida de archivos de hasta 64 MB](img/hardening_y_subida.PNG)

---

## 4. Informe de auditoría con WPScan

Para comprobar el efecto real de las medidas de seguridad, pasé **WPScan** contra `https://localhost:8443` (usando `--disable-tls-checks` por ser un certificado autofirmado) antes de ejecutar `provision/security.sh` y volví a pasarlo después de aplicar el refuerzo.

### Resultado antes del refuerzo

![Resultado de WPScan antes del refuerzo](img/wpscan_antes.PNG)

### Resultado después del refuerzo

![Resultado de WPScan después del refuerzo](img/wpscan_despues.PNG)

### Resumen de hallazgos y medidas aplicadas

| Hallazgo | Riesgo | Medida aplicada | Resultado después |
| :--- | :--- | :--- | :--- |
| La cabecera `Server` mostraba la versión exacta de Nginx | Bajo | Activación de `server_tokens off;` en `/etc/nginx/nginx.conf` | La cabecera muestra solo `nginx` sin versión |
| El archivo `readme.html` era accesible y revelaba la versión de WordPress | Medio | Eliminación de `readme.html` y `license.txt` en `security.sh` | Al acceder a `/readme.html` devuelve error `404 Not Found` |
| La etiqueta meta `generator` exponía la versión de WordPress en el HTML | Bajo | Eliminación del filtro `wp_generator` en WordPress | WPScan no detecta la versión mediante metadatos HTML |
| Posibilidad de editar archivos PHP de temas y plugins desde el panel | Alto | Configuración de `DISALLOW_FILE_EDIT` a `true` en `wp-config.php` | Desaparece el editor de temas y plugins del panel |
| Sin límite de intentos fallidos en el formulario de acceso (`wp-login.php`) | Medio | Instalación y activación del plugin *Limit Login Attempts Reloaded* | Se bloquean los intentos repetidos de inicio de sesión |
| Riesgo de acceso directo a ficheros ocultos o ejecución PHP en `uploads` | Alto | Reglas `deny all` en Nginx para ficheros ocultos, `wp-config.php` y `.php` en `uploads` | Cualquier petición devuelve `403 Forbidden` |

---

## 5. Problemas encontrados y cómo se resolvieron

1. **Redirección de HTTP a HTTPS sin el puerto `8443`:**
   * *Qué pasaba:* Al poner `return 301 https://$host$request_uri;` en Nginx, al entrar en `http://localhost:8080` redirigía a `https://localhost` (puerto `443`) en vez de al `8443`, fallando la conexión desde Windows. * *Cómo lo solucioné:* Indiqué el puerto explícitamente en la regla de redirección (`return 301 https://localhost:8443$request_uri;`) y configuré tanto `WP_HOME` como `WP_SITEURL` con `:8443`.

2. **Aviso de certificado inválido por falta de SAN:**
   * *Qué pasaba:* Al generar el certificado solo con `CN=localhost`, Chrome y Edge seguían marcando error de nombre alternativo del sujeto.
   * *Cómo lo solucioné:* Añadí `-addext "subjectAltName=DNS:localhost,IP:127.0.0.1"` al generar el certificado con `openssl` en `provision/https.sh`.

3. **Permisos y advertencias al ejecutar WP-CLI como `root`:**
   * *Qué pasaba:* Como Vagrant ejecuta los scripts de shell como `root`, WP-CLI avisaba de que no es recomendable usarlo como superusuario y dejaba ficheros con propietario `root`.
   * *Cómo lo solucioné:* Ejecuté todos los comandos de WP-CLI con `sudo -u www-data` y ajusté al final los permisos `755`, `644` y `640`.

4. **Error `413 Request Entity Too Large` al subir archivos grandes:**
   * *Qué pasaba:* Aunque había subido `upload_max_filesize` y `post_max_size` a `64M` en PHP, Nginx cortaba las subidas de más de 1 MB.
   * *Cómo lo solucioné:* Añadí `client_max_body_size 64M;` dentro del bloque `server` de Nginx y reinicié ambos servicios.

5. **Fallo inicial durante el aprovisionamiento con `vagrant up`:**
   * *Qué pasaba:* Durante las primeras pruebas de aprovisionamiento se produjo un error de ejecución en el arranque al encadenar comandos sin comprobar el estado previo de los paquetes y servicios.
   * *Cómo lo solucioné:* Se añadió `set -e` y `DEBIAN_FRONTEND=noninteractive` al inicio de los scripts junto con comprobaciones previas antes de crear usuarios o bases de datos.

![Error durante las pruebas iniciales de vagrant up](img/Error_vagrantup.PNG)

---

## 6. Bibliografía

* Documentación oficial de Vagrant: <https://developer.hashicorp.com/vagrant/docs>
* Documentación oficial de Nginx: <https://nginx.org/en/docs/>
* Manual de comandos de WP-CLI: <https://make.wordpress.org/cli/handbook/>
* Guía de seguridad de WordPress (*Hardening WordPress*): <https://developer.wordpress.org/advanced-administration/security/hardening/>
* Repositorio y documentación de WPScan: <https://github.com/wpscanteam/wpscan>
* **Uso de herramientas de Inteligencia Artificial:** Utilicé **Google Gemini** el **11 de diciembre de 2026** como apoyo para revisar la sintaxis de los bloques de Nginx (redirección al puerto mapeado `8443` y HTTP/2), depurar los permisos de WP-CLI con `www-data` y estructurar la tabla de hallazgos del informe de auditoría.
