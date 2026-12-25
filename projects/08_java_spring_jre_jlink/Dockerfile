# ============================================
# STAGE 1: BUILD APPLICATION & CUSTOM JRE
# ============================================
FROM maven:3.9.9-eclipse-temurin-21 AS builder

WORKDIR /build

# Copy dependency manifest first for better caching
COPY pom.xml .

RUN mvn dependency:go-offline -B

# Copy application source
COPY src ./src

# Compile Spring Boot application
RUN mvn clean package -DskipTests -B

# Generate minimal custom JRE with jlink
RUN jlink \
    --module-path "$JAVA_HOME/jmods" \
    --add-modules java.base,java.compiler,java.desktop,java.instrument,java.management,java.naming,java.net.http,java.prefs,java.scripting,java.security.jgss,java.sql,java.transaction.xa,java.xml,jdk.crypto.ec,jdk.unsupported,jdk.zipfs \
    --strip-debug \
    --no-man-pages \
    --no-header-files \
    --compress=2 \
    --bind-services \
    --output /opt/java

# ============================================
# STAGE 2: PRODUCTION RUNTIME
# ============================================
FROM ubuntu:24.04 AS runtime

WORKDIR /app

# Copy custom Java runtime
COPY --from=builder /opt/java /opt/java

# Copy compiled Spring Boot application
COPY --from=builder /build/target/jlink-demo-1.0.0.jar /app/app.jar

# Run as non-root user
USER 10001:10001

# Application port
EXPOSE 8080

# Start application (exec form)
ENTRYPOINT ["/opt/java/bin/java", "-jar", "/app/app.jar"]
