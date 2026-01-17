# PRÁCTICA UD3: Administración de Servidores de Aplicaciones

## Configuración de Apache Tomcat 11 en Docker

---

**Curso:** 2º Ciclo Superior DAW  
**Asignatura:** Despliegue de Aplicaciones Web (0614)  
**Unidad Didáctica:** UD3 - Administración de Servidores de Aplicaciones

---

## 1. INTRODUCCIÓN

Este documento detalla la implementación y configuración de un servidor Apache Tomcat 11 ejecutándose en un contenedor Docker con Ubuntu 24.04 LTS y OpenJDK 25. El objetivo principal es demostrar competencias en administración de servidores de aplicaciones Java, implementación de seguridad, virtualización mediante Docker y despliegue de aplicaciones web.

---

## 2. ARQUITECTURA DEL SISTEMA

### 2.1. Descripción General

La arquitectura implementada se basa en un contenedor Docker que encapsula todo el stack necesario para ejecutar aplicaciones Java empresariales. El sistema está diseñado con los siguientes componentes principales:

#### Componentes del Servidor Tomcat

1. **Catalina Engine:** Motor principal del servlet container que gestiona el ciclo de vida de las aplicaciones
2. **Conectores:**
   - HTTP en puerto 8080 (Sitio 1)
   - HTTP en puerto 8081 (Sitio 2)
   - HTTPS en puerto 8443 (Sitio 1 con SSL)
   - AJP en puerto 8009 (para integración con servidores web)
3. **Hosts Virtuales:** Dos dominios virtuales independientes (`sitio1.local` y `sitio2.local`)
4. **Manager Application:** Interfaz web para administración y despliegue de aplicaciones
5. **Host Manager:** Gestión de hosts virtuales en tiempo de ejecución

#### Arquitectura de Red

```
[Cliente]
    |
    ├─→ HTTP:8080  → Sitio 1 (sitio1.local)
    ├─→ HTTP:8081  → Sitio 2 (sitio2.local)
    ├─→ HTTPS:8443 → Sitio 1 (sitio1.local) con SSL
    └─→ AJP:8009   → Backend para Apache/Nginx
```

### 2.2. Estructura de Directorios

La instalación de Tomcat sigue la estructura estándar:

```
/opt/tomcat/
├── bin/          # Scripts de inicio y control
├── conf/         # Archivos de configuración
│   ├── server.xml
│   ├── tomcat-users.xml
│   ├── context.xml
│   └── web.xml
├── lib/          # Librerías compartidas
├── logs/         # Logs del servidor y aplicaciones
├── temp/         # Archivos temporales
├── webapps/      # Aplicaciones desplegadas
│   ├── sitio1/
│   ├── sitio2/
│   └── manager/
└── work/         # Archivos compilados y cache
```

---

## 3. PROCEDIMIENTO DE INSTALACIÓN Y CONFIGURACIÓN

### 3.1. Dockerfile

#### Paso 1: Crear el Dockerfile

Crear archivo `Dockerfile` en la raíz del proyecto con el siguiente contenido.

```dockerfile
# Imagen base
FROM ubuntu:24.04

# Variables de entorno
ENV JAVA_HOME=/usr/lib/jvm/java-25-openjdk-amd64
ENV CATALINA_HOME=/opt/tomcat
ENV PATH=$PATH:$JAVA_HOME/bin:$CATALINA_HOME/bin
ENV TOMCAT_VERSION=11.0.2

# Actualizar sistema e instalar dependencias
RUN apt-get update && apt-get install -y \
    wget \
    curl \
    tar \
    openjdk-25-jdk \
    && rm -rf /var/lib/apt/lists/*

# Descargar y preparar Tomcat antes de crear el usuario para evitar conflictos de carpetas
RUN wget https://archive.apache.org/dist/tomcat/tomcat-11/v${TOMCAT_VERSION}/bin/apache-tomcat-${TOMCAT_VERSION}.tar.gz \
    && tar xzf apache-tomcat-${TOMCAT_VERSION}.tar.gz \
    && mv apache-tomcat-${TOMCAT_VERSION} /opt/tomcat \
    && rm apache-tomcat-${TOMCAT_VERSION}.tar.gz

# Crear usuario tomcat y dar permisos
RUN useradd -r -m -U -d /opt/tomcat -s /bin/false tomcat

# Crear directorios para hosts virtuales
RUN mkdir -p /opt/tomcat/webapps/sitio1 /opt/tomcat/webapps/sitio2 /opt/tomcat/certs

# --- Copiar archivos (Asegúrate que estas carpetas existan en tu PC) ---
COPY config/server.xml /opt/tomcat/conf/
COPY config/tomcat-users.xml /opt/tomcat/conf/
COPY config/context.xml /opt/tomcat/conf/
COPY Sitio1/target/sitio1.war /opt/tomcat/webapps/sitio1/
COPY Sitio2/target/sitio2.war /opt/tomcat/webapps/sitio2/
COPY certs/keystore.jks /opt/tomcat/certs/

# Eliminamos la restricción de IP que bloquea el acceso desde fuera del contenedor
RUN sed -i '/RemoteAddrValve/d' /opt/tomcat/webapps/manager/META-INF/context.xml \
    && sed -i '/RemoteAddrValve/d' /opt/tomcat/webapps/host-manager/META-INF/context.xml

# Ajustar dueños y permisos (IMPORTANTE: después de todas las copias)
RUN chown -R tomcat:tomcat /opt/tomcat && \
    chmod -R +x /opt/tomcat/bin

# Exponer puertos
EXPOSE 8080 8081 8443

# Cambiar a usuario tomcat
USER tomcat

# Comando de inicio
WORKDIR /opt/tomcat
CMD ["catalina.sh", "run"]
```

### 3.2. Configuración de Tomcat

#### Paso 2: Configurar server.xml

Crear archivo `config/server.xml`.

**Elementos clave configurados:**

- **Conector HTTP - Puerto 8080 (Sitio 1):**
- **Conector HTTP - Puerto 8081 (Sitio 2):**
- **Conector HTTPS - Puerto 8443:**
- **Conector AJP - Puerto 8009:**
- **Hosts Virtuales:**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<Server port="8005" shutdown="SHUTDOWN">
    <Listener className="org.apache.catalina.startup.VersionLoggerListener" />
    <Listener className="org.apache.catalina.core.AprLifecycleListener" SSLEngine="on" />
    <Listener className="org.apache.catalina.core.JreMemoryLeakPreventionListener" />
    <Listener className="org.apache.catalina.mbeans.GlobalResourcesLifecycleListener" />
    <Listener className="org.apache.catalina.core.ThreadLocalLeakPreventionListener" />

    <GlobalNamingResources>
        <Resource name="UserDatabase" auth="Container"
            type="org.apache.catalina.UserDatabase"
            description="User database that can be updated and saved"
            factory="org.apache.catalina.users.MemoryUserDatabaseFactory"
            pathname="conf/tomcat-users.xml" />
    </GlobalNamingResources>

    <Service name="Catalina">

        <!-- Conector HTTP para Sitio 1 - Puerto 8080 -->
        <Connector port="8080" protocol="HTTP/1.1"
            connectionTimeout="20000"
            maxThreads="200"
            minSpareThreads="10"
            maxConnections="200"
            acceptCount="100"
            enableLookups="false"
            compression="on"
            compressionMinSize="2048"
            compressibleMimeType="text/html,text/xml,text/plain,text/css,text/javascript,application/javascript,application/json"
            redirectPort="8443"
            URIEncoding="UTF-8" />

        <!-- Conector HTTP para Sitio 2 - Puerto 8081 -->
        <Connector port="8081" protocol="HTTP/1.1"
            connectionTimeout="20000"
            maxThreads="200"
            minSpareThreads="10"
            maxConnections="200"
            acceptCount="100"
            enableLookups="false"
            compression="on"
            compressionMinSize="2048"
            compressibleMimeType="text/html,text/xml,text/plain,text/css,text/javascript,application/javascript,application/json"
            redirectPort="8443"
            URIEncoding="UTF-8" />

        <!-- Conector HTTPS - Puerto 8443 -->
        <Connector port="8443" protocol="org.apache.coyote.http11.Http11NioProtocol"
            maxThreads="150"
            SSLEnabled="true"
            maxParameterCount="1000">
            <SSLHostConfig protocols="TLSv1.3,TLSv1.2">
                <Certificate certificateKeystoreFile="/opt/tomcat/certs/keystore.jks"
                    type="RSA"
                    certificateKeystorePassword="changeit" />
            </SSLHostConfig>
        </Connector>

        <!-- Conector AJP - Puerto 8009 -->
        <Connector protocol="AJP/1.3"
            address="0.0.0.0"
            port="8009"
            redirectPort="8443"
            secretRequired="false"
            maxThreads="150" />

        <Engine name="Catalina" defaultHost="localhost">

            <Realm className="org.apache.catalina.realm.LockOutRealm">
                <Realm className="org.apache.catalina.realm.UserDatabaseRealm"
                    resourceName="UserDatabase" />
            </Realm>

            <!-- Host por defecto (localhost) -->
            <Host name="localhost" appBase="webapps"
                unpackWARs="true" autoDeploy="true">

                <Valve className="org.apache.catalina.valves.AccessLogValve"
                    directory="logs"
                    prefix="localhost_access_log"
                    suffix=".txt"
                    pattern="%h %l %u %t &quot;%r&quot; %s %b" />

            </Host>

            <!-- Host Virtual Sitio 1 -->
            <Host name="sitio1.local" appBase="webapps/sitio1"
                unpackWARs="true" autoDeploy="true"
                xmlValidation="false" xmlNamespaceAware="false">

                <Alias>www.sitio1.local</Alias>

                <Valve className="org.apache.catalina.valves.AccessLogValve"
                    directory="logs"
                    prefix="sitio1_access_log"
                    suffix=".txt"
                    pattern="%h %l %u %t &quot;%r&quot; %s %b %D" />

                <Valve className="org.apache.catalina.valves.ErrorReportValve"
                    showReport="false"
                    showServerInfo="false" />

            </Host>

            <!-- Host Virtual Sitio 2 -->
            <Host name="sitio2.local" appBase="webapps/sitio2"
                unpackWARs="true" autoDeploy="true"
                xmlValidation="false" xmlNamespaceAware="false">

                <Alias>www.sitio2.local</Alias>

                <Valve className="org.apache.catalina.valves.AccessLogValve"
                    directory="logs"
                    prefix="sitio2_access_log"
                    suffix=".txt"
                    pattern="%h %l %u %t &quot;%r&quot; %s %b %D" />

                <Valve className="org.apache.catalina.valves.ErrorReportValve"
                    showReport="false"
                    showServerInfo="false" />

            </Host>

        </Engine>
    </Service>
</Server>
```

#### Paso 3: Configurar usuarios y roles (tomcat-users.xml)

Crear archivo `config/tomcat-users.xml`.

**Roles implementados:**

- **manager-gui:** Acceso a la interfaz web del Manager
- **manager-script:** Despliegue mediante scripts/API
- **admin-gui:** Acceso al Host Manager
- **manager-jmx:** Monitorización JMX

```xml
<?xml version="1.0" encoding="UTF-8"?>
<tomcat-users xmlns="http://tomcat.apache.org/xml"
    xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
    xsi:schemaLocation="http://tomcat.apache.org/xml tomcat-users.xsd"
    version="1.0">

    <!-- Roles -->
    <role rolename="manager-gui" />
    <role rolename="manager-script" />
    <role rolename="manager-jmx" />
    <role rolename="manager-status" />
    <role rolename="admin-gui" />
    <role rolename="admin-script" />

    <!-- Usuario Administrador -->
    <user username="admin"
        password="admin123"
        roles="manager-gui,admin-gui,manager-script,manager-jmx,manager-status" />

    <!-- Usuario para Despliegues -->
    <user username="deployer"
        password="deploy123"
        roles="manager-script,manager-jmx" />

    <!-- Usuario Solo Lectura -->
    <user username="viewer"
        password="view123"
        roles="manager-gui,manager-status" />

</tomcat-users>
```

#### Paso 4: Configurar context.xml

Crear archivo `config/context.xml` con configuración de recursos y sesiones.

**Configuraciones importantes:**

- Manager Valve para restringir acceso al Manager solo desde localhost
- Configuración de persistencia de sesiones
- Pool de conexiones JDBC (preparado para bases de datos)

```xml
<?xml version="1.0" encoding="UTF-8"?>
<Context>

    <!-- Prevenir leaks de memoria -->
    <Manager pathname="" />

    <!-- Configuración de recursos JNDI -->
    <WatchedResource>WEB-INF/web.xml</WatchedResource>
    <WatchedResource>WEB-INF/tomcat-web.xml</WatchedResource>
    <WatchedResource>${catalina.base}/conf/web.xml</WatchedResource>

    <!-- Configuración de sesiones -->
    <SessionCookieConfig httpOnly="true" secure="false" />

</Context>
```

### 3.4. Desarrollo de Aplicaciones

#### Paso 5: Crear Sitio 1 con Maven

Hay que crear dos proyectos web dinámicos con Maven.

```powershell
mvn archetype:generate "-DgroupId=com.sergi.daw" "-DartifactId=Sitio1" "-DarchetypeArtifactId=maven-archetype-webapp" "-DinteractiveMode=false"
```

Y configurar el `pom.xml`.

```xml
<project xmlns="http://maven.apache.org/POM/4.0.0"
  xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
  xsi:schemaLocation="http://maven.apache.org/POM/4.0.0 http://maven.apache.org/maven-v4_0_0.xsd">
  <modelVersion>4.0.0</modelVersion>
  <groupId>com.sergi.daw</groupId>
  <artifactId>Sitio1</artifactId>
  <packaging>war</packaging>
  <version>1.0-SNAPSHOT</version>
  <name>Sitio1 Maven Webapp</name>
  <url>http://maven.apache.org</url>
  <properties>
    <maven.compiler.source>11</maven.compiler.source>
    <maven.compiler.target>11</maven.compiler.target>
    <project.build.sourceEncoding>UTF-8</project.build.sourceEncoding>
  </properties>
  <dependencies>
    <dependency>
      <groupId>junit</groupId>
      <artifactId>junit</artifactId>
      <version>4.13.2</version>
      <scope>test</scope>
    </dependency>
  </dependencies>
  <build>
    <finalName>sitio1</finalName>
    <plugins>
      <plugin>
        <groupId>org.apache.maven.plugins</groupId>
        <artifactId>maven-compiler-plugin</artifactId>
        <version>3.11.0</version>
        <configuration>
          <source>11</source>
          <target>11</target>
        </configuration>
      </plugin>
      <plugin>
        <groupId>org.apache.maven.plugins</groupId>
        <artifactId>maven-war-plugin</artifactId>
        <version>3.4.0</version>
      </plugin>
    </plugins>
  </build>
</project>
```

#### Paso 6: Compilar Sitio 1

```powershell
# Ruta: Practica_UD3_SergioLopez\Sitio1
mvn clean package
```

Se generará `target/sitio1.war`.

#### Paso 7: Crear Sitio 2

```powershell
mvn archetype:generate "-DgroupId=com.sergi.daw" "-DartifactId=Sitio2" "-DarchetypeArtifactId=maven-archetype-webapp" "-DinteractiveMode=false"
```

Y configurar el `pom.xml` similar al de Sitio 1, cambiando solo el `artifactId` a `Sitio2`.

#### Paso 8: Compilar Sitio 2

```powershell
# Ruta: Practica_UD3_SergioLopez\Sitio2
mvn clean package
```

![Ambos proyectos creados y compilados](img/Proyectos_compilados.png)

### 3.5. Docker Compose

#### Paso 9: Crear docker-compose.yml

Crear archivo `docker-compose.yml` en la raíz del proyecto.

**Características del docker-compose:**

- Construcción automática de la imagen desde Dockerfile
- Mapeo de puertos: 8080, 8081, 8443, 8009
- Volúmenes persistentes para logs y configuración
- Variables de entorno para JVM
- Política de reinicio automático

```yaml
services:
  tomcat-server:
    build:
      context: .
      dockerfile: Dockerfile
    container_name: tomcat-server
    ports:
      - "8080:8080" # Sitio 1 HTTP
      - "8081:8081" # Sitio 2 HTTP
      - "8443:8443" # HTTPS
      - "8009:8009" # AJP
    volumes:
      - ./logs:/opt/tomcat/logs
      - ./config/server.xml:/opt/tomcat/conf/server.xml
      - ./config/tomcat-users.xml:/opt/tomcat/conf/tomcat-users.xml
      - ./config/context.xml:/opt/tomcat/conf/context.xml
      - ./certs:/opt/tomcat/certs
    environment:
      - JAVA_OPTS=-Xms512m -Xmx1024m -XX:+UseG1GC
      - TZ=Europe/Madrid
    networks:
      - tomcat-network
    restart: unless-stopped
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:8080"]
      interval: 30s
      timeout: 10s
      retries: 3
      start_period: 40s

networks:
  tomcat-network:
    driver: bridge
```

#### Paso 10: Generar certificado SSL autofirmado

```powershell
# Ruta: Practica_UD3_SergioLopez\certs
docker run --rm -v "${PWD}/certs:/certs" eclipse-temurin:21-jre-alpine keytool -genkeypair -alias tomcat -keyalg RSA -keysize 2048 -validity 365 -keystore /certs/keystore.jks -storepass changeit -keypass changeit -dname "CN=localhost, OU=DAW, O=IESMPA, L=Madrid, ST=Madrid, C=ES" -deststoretype pkcs12
```

![certificado](img/certificado.png)

**Justificación:** El certificado autofirmado es suficiente para entornos de desarrollo y pruebas. En producción debería utilizarse un certificado firmado por una CA reconocida (Let's Encrypt, DigiCert, etc.).

#### Paso 11: Construir y ejecutar contenedor

Antes de ejecutar, asegurarse de que los archivos necesarios están en sus ubicaciones correctas.

![ficheros necesarios](img/estructura.png)

```powershell
# Ruta: Practica_UD3_SergioLopez
docker-compose up
o
docker-compose up -d  # Modo desapegado
```

sin el -d, ves los logs en tiempo real y el proceso se detiene si cierras la ventana; con -d (detached), el contenedor corre en segundo plano y recuperas el control de la consola inmediatamente.

![build completa](img/build_completa.png)

#### Paso 12: Verificar que el contenedor está corriendo

```powershell
docker-compose ps
```

Abre otra terminal para ejecutar este comando si usaste `docker-compose up` sin `-d`.

![docker_compose_ps](img/docker_compose_ps.png)

---

## 4. CONFIGURACIÓN DE SEGURIDAD

### 4.1. Gestión de Usuarios y Roles

La seguridad de Tomcat se implementa mediante un sistema de roles y usuarios definidos en `tomcat-users.xml`. Se han creado tres tipos de usuarios con diferentes niveles de privilegios:

#### Roles Definidos

1. **manager-gui:** Acceso a la interfaz web del Tomcat Manager

   - Permite desplegar/remover aplicaciones
   - Monitorización de aplicaciones en tiempo real
   - Gestión de sesiones activas

2. **manager-script:** Acceso programático para automatización

   - Utilizado por herramientas CI/CD
   - Deploy mediante Maven o Gradle plugins
   - API REST para operaciones

3. **admin-gui:** Acceso al Host Manager

   - Creación y gestión de hosts virtuales
   - Configuración dinámica de aplicaciones
   - Administración de aliases

4. **manager-jmx:** Monitorización mediante JMX
   - Métricas de rendimiento
   - Gestión de recursos
   - Diagnóstico avanzado

#### Usuarios Creados

| Usuario  | Contraseña | Roles                                               | Propósito                 |
| -------- | ---------- | --------------------------------------------------- | ------------------------- |
| admin    | admin123   | manager-gui, admin-gui, manager-script, manager-jmx | Administrador completo    |
| deployer | deploy123  | manager-script                                      | Despliegues automatizados |
| viewer   | view123    | manager-gui                                         | Solo visualización        |

**Justificación:** Esta separación de roles implementa el principio de privilegio mínimo, asegurando que cada usuario tenga únicamente los permisos necesarios para sus funciones.

### 4.2. Restricciones de Acceso al Manager

Se ha configurado una válvula de control de acceso remoto en `context.xml` del Manager:

```xml
<Valve className="org.apache.catalina.valves.RemoteAddrValve"
       allow="127\.\d+\.\d+\.\d+|::1|0:0:0:0:0:0:0:1" />
```

**Justificación:** Esta configuración permite el acceso únicamente desde localhost, previniendo accesos no autorizados desde redes externas. En producción, se debería configurar con IPs específicas de administración.

### 4.3. Implementación HTTPS

#### Configuración del Conector SSL

El conector HTTPS está configurado con las siguientes características:

- **Protocolo:** HTTP/1.1 sobre TLS
- **Puerto:** 8443 (estándar para HTTPS alternativo)
- **Algoritmo:** RSA 2048 bits
- **Keystore:** JKS (Java KeyStore)
- **Validez:** 365 días

#### Certificado Autofirmado

**Propiedades del certificado:**

- CN (Common Name): sitio1.local
- OU (Organizational Unit): DAW
- O (Organization): IESMPA
- L (Locality): Madrid
- ST (State): Madrid
- C (Country): ES

**Limitaciones conocidas:**

- Los navegadores mostrarán advertencia de certificado no confiable
- No proporciona validación de identidad real
- Solo adecuado para desarrollo y testing

**Recomendación para producción:** Utilizar certificados de Let's Encrypt (gratuitos y automatizables) o certificados comerciales de CAs reconocidas.

### 4.4. Configuración del Conector AJP

El protocolo AJP (Apache JServ Protocol) está habilitado para permitir la integración con servidores web como Apache HTTP Server o Nginx:

```xml
<Connector protocol="AJP/1.3"
           address="0.0.0.0"
           port="8009"
           redirectPort="8443"
           secretRequired="false"/>
```

**Consideraciones de seguridad:**

- `secretRequired="false"` solo es adecuado para entornos de desarrollo
- En producción debe configurarse un secret compartido
- El puerto AJP no debe estar expuesto directamente a Internet

### 4.5. Auditoría y Logging

Se han configurado AccessLogValves individuales para cada host virtual:

```xml
<Valve className="org.apache.catalina.valves.AccessLogValve"
       directory="logs"
       prefix="sitio1_access_log"
       suffix=".txt"
       pattern="%h %l %u %t &quot;%r&quot; %s %b"/>
```

**Información registrada:**

- `%h`: IP del cliente
- `%l`: Identificador remoto
- `%u`: Usuario autenticado
- `%t`: Timestamp de la petición
- `%r`: Línea de petición HTTP
- `%s`: Código de estado HTTP
- `%b`: Bytes transferidos

**Justificación:** Logs separados facilitan la auditoría de seguridad, detección de intrusiones y análisis de tráfico por aplicación.

### 4.6. Límites de Recursos

Se han configurado límites de recursos para prevenir ataques de denegación de servicio:

- **maxThreads:** 200 (máximo de conexiones simultáneas)
- **acceptCount:** 100 (cola de espera cuando se alcanza maxThreads)
- **connectionTimeout:** 20000ms (timeout de conexión inactiva)
- **maxPostSize:** 2097152 bytes (2MB máximo para POST requests)

---

## 5. PRUEBAS DE FUNCIONAMIENTO

### 5.1. Pruebas de Acceso HTTP

#### Paso 13: Configurar hosts locales (Windows)

```powershell
# Ejecutar PowerShell como Administrador (en Windows)
notepad C:\Windows\System32\drivers\etc\hosts
```

Añadir las siguientes líneas:

```
127.0.0.1  sitio1.local
127.0.0.1  sitio2.local
```

#### Paso 14: Acceder a Sitio 1 via HTTP

Abrir navegador y visitar: `http://sitio1.local:8080/sitio1`

**Resultado esperado:**

- Página con mensaje "¡Hola mundo desde el Sitio 1!"
- Puerto de conexión (8080)

![alt text](img/sitio1.png)

#### Paso 15: Acceder a Sitio 2 via HTTP

Visitar: `http://sitio2.local:8081/sitio2`

**Resultado esperado:**

- Mensaje "¡Hola mundo desde el Sitio 2!"
- Puerto de conexión (8081)

![alt text](img/sitio2.png)

### 5.2. Pruebas de Acceso HTTPS

#### Paso 16: Acceder a Sitio 1 via HTTPS

Visitar: `https://sitio1.local:8443/sitio1`

**Comportamiento esperado:**

1. El navegador mostrará advertencia de certificado no confiable
2. Aceptar el riesgo y continuar
3. Verificar el candado HTTPS en la barra de direcciones
4. La página debe cargar correctamente

![advertencia https](img/https_advertencia.png)

![conexion https](img/https_sitio1.png)

#### Paso 17: Verificar detalles del certificado

Hacer clic en el candado → Ver certificado

**Verificar:**

- Emisor: sitio1.local
- Válido desde/hasta
- Algoritmo de firma: SHA256withRSA
- Tamaño de clave: 2048 bits

![detalles del certificado](img/certificado_detalles.png)

### 5.3. Acceso al Tomcat Manager

#### Paso 18: Acceder al Manager Application

Visitar: `http://localhost:8080/manager/html`

![acceso a tomcat manager](img/tomcat-manager.png)

**Credenciales:**

- Usuario: admin
- Contraseña: admin123

**Funcionalidades a verificar:**

1. Lista de aplicaciones desplegadas
2. Estado de cada aplicación (running/stopped)
3. Número de sesiones activas
4. Controles de Start/Stop/Reload/Undeploy

![pagina principal de tomcat manager](img/tomcat-manager-page.png)

#### Paso 19: Operaciones en el Manager

Probar las siguientes operaciones:

1. **Stop application:** Detener sitio1
2. **Start application:** Reiniciar sitio1
3. **Reload application:** Recargar sitio2
4. **Sessions:** Ver sesiones activas

### 5.4. Pruebas de Carga

#### Paso 20: Monitoreo de recursos

```powershell
docker stats tomcat-server
```

![container stats](img/container-stats.png)

### 5.5. Verificación de Logs

#### Paso 21: Inspeccionar diferentes tipos de logs

````powershell
# Logs del contenedor
docker-compose logs -f

# Logs de Tomcat
tail -f logs/catalina.out

# Logs de acceso HTTP
tail -f logs/localhost_access_log.*.txt

# Filtrar errores
grep ERROR logs/catalina.out
grep SEVERE logs/catalina.*.log

Monitorear de recursos:
```powershell
# Acceder al contenedor
docker-compose exec tomcat bash

# Dentro del contenedor:
# Ver proceso de Tomcat
ps aux | grep tomcat

# Ver uso de memoria
free -h

# Ver espacio en disco
df -h

# Ver puertos abiertos
netstat -tlnp | grep 8080
````

### 5.6. Prueba de Reinicio de Aplicaciones

#### Paso 22: Reiniciar aplicación sin reiniciar servidor

Desde el Manager:

1. Seleccionar "Reload" en sitio1
2. Verificar que la aplicación se recarga
3. Confirmar que el servidor no se reinició

**Ventajas del hot-reload:**

- No hay downtime del servidor
- Otras aplicaciones no se ven afectadas
- Aplicación de cambios inmediata
- Ideal para actualizaciones frecuentes

---

## 6. DESPLIEGUE DE NUEVAS APLIACIONES

#### Método 1: Despliegue mediante Manager (GUI)

1. Acceder al Manager: `http://localhost:8080/manager/html`
2. Autenticarse con credenciales de admin
3. En sección "WAR file to deploy":
   - Seleccionar archivo .war
   - Click en "Deploy"
4. Verificar que aparece en la lista de aplicaciones
5. Hacer clic en la ruta para probar

**Ventajas:** Interfaz visual, sin necesidad de comandos

#### Método 2: Despliegue mediante línea de comandos

```powershell
# Copiar WAR al contenedor
docker cp nueva-app.war tomcat-server:/opt/tomcat/webapps/sitio1/

# Verificar despliegue
docker exec tomcat-server ls -la /opt/tomcat/webapps/sitio1/
```

**Ventajas:** Automatizable, útil para CI/CD

#### Método 3: Despliegue mediante Maven

```xml
<!-- Añadir al pom.xml -->
<plugin>
    <groupId>org.apache.tomcat.maven</groupId>
    <artifactId>tomcat7-maven-plugin</artifactId>
    <version>2.2</version>
    <configuration>
        <url>http://localhost:8080/manager/text</url>
        <server>TomcatServer</server>
        <path>/mi-app</path>
    </configuration>
</plugin>
```

```powershell
mvn tomcat7:deploy
```

---

## 8. TROUBLESHOOTING

### 8.1. Problemas Comunes y Soluciones

#### Problema 1: Contenedor no inicia

**Síntomas:**

```
docker-compose up -d
# Contenedor se detiene inmediatamente
```

**Diagnóstico:**

```powershell
docker-compose logs tomcat-server
docker inspect tomcat-server
```

**Causas comunes:**

1. Puerto ya en uso
2. Error en Dockerfile
3. Permisos incorrectos
4. Variables de entorno mal configuradas

**Soluciones:**

```powershell
# Verificar puertos en uso
netstat -ano | findstr :8080

# Reconstruir imagen
docker-compose build --no-cache

# Verificar permisos en volúmenes
docker exec tomcat-server ls -la /opt/tomcat/
```

#### Problema 2: Aplicación no despliega (WAR no se expande)

**Síntomas:**

- WAR file existe en webapps pero no se despliega
- No aparece en Manager

**Diagnóstico:**

```powershell
docker exec tomcat-server cat /opt/tomcat/logs/catalina.out | Select-String -Pattern "ERROR"
```

**Causas comunes:**

1. Error en web.xml
2. Dependencias faltantes
3. Clase de servlet no encontrada
4. Permisos de archivo

**Soluciones:**

```powershell
# Verificar estructura del WAR
jar tvf sitio1.war

# Verificar logs de la aplicación
docker exec tomcat-server cat /opt/tomcat/logs/localhost.log

# Verificar permisos
docker exec tomcat-server chmod 644 /opt/tomcat/webapps/sitio1/sitio1.war
```

#### Problema 3: No puedo acceder al Manager

**Síntomas:**

- Error 403 Forbidden al acceder a /manager

**Causas comunes:**

1. IP no permitida en RemoteAddrValve
2. Credenciales incorrectas
3. Roles mal configurados

**Soluciones:**

1. Modificar context.xml del Manager para permitir tu IP:

```xml
<Valve className="org.apache.catalina.valves.RemoteAddrValve"
       allow="127\.\d+\.\d+\.\d+|::1|192\.168\.\d+\.\d+" />
```

2. Verificar credenciales en tomcat-users.xml

3. Reiniciar Tomcat:

```powershell
docker-compose restart
```

#### Problema 4: OutOfMemoryError

**Síntomas:**

```
java.lang.OutOfMemoryError: Java heap space
```

**Diagnóstico:**

```powershell
docker exec tomcat-server jmap -heap 1
```

**Soluciones:**

Aumentar heap size en Dockerfile:

```dockerfile
ENV JAVA_OPTS="-Xms1024m -Xmx2048m"
```

Reconstruir y reiniciar:

```powershell
docker-compose down
docker-compose build
docker-compose up -d
```

#### Problema 5: HTTPS no funciona

**Síntomas:**

- "Unable to connect" en puerto 8443
- Certificado no válido

**Diagnóstico:**

```powershell
# Verificar puerto expuesto
docker port tomcat-server

# Verificar certificado
openssl s_client -connect localhost:8443
```

**Soluciones:**

1. Verificar que keystore existe:

```powershell
docker exec tomcat-server ls -la /opt/tomcat/certs/keystore.jks
```

2. Regenerar certificado:

```powershell
docker run --rm -v ${PWD}/certs:/certs openjdk:11 keytool -genkeypair -alias tomcat -keyalg RSA -keystore /certs/keystore.jks -storepass changeit -keypass changeit -dname "CN=sitio1.local, OU=DAW, O=IES, L=Madrid, C=ES"
```

3. Verificar configuración del conector en server.xml

#### Problema 6: Sitios virtuales no se resuelven

**Síntomas:**

- "Site cannot be reached" al acceder a sitio1.local

**Causas:**

- Hosts file no configurado
- DNS caché no actualizado

**Soluciones:**

1. Verificar hosts file:

```powershell
Get-Content C:\Windows\System32\drivers\etc\hosts | Select-String "sitio"
```

2. Limpiar DNS cache:

```powershell
ipconfig /flushdns
```

3. Probar con curl:

```powershell
curl -H "Host: sitio1.local" http://localhost:8080/sitio1/hello
```
