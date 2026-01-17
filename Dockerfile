# Imagen base
FROM ubuntu:24.04

# Variables de entorno
ENV JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64
ENV CATALINA_HOME=/opt/tomcat
ENV PATH=$PATH:$JAVA_HOME/bin:$CATALINA_HOME/bin
ENV TOMCAT_VERSION=11.0.2

# Actualizar sistema e instalar dependencias
RUN apt-get update && apt-get install -y \
    wget \
    curl \
    tar \
    openjdk-21-jdk \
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