# Multi-stage build for Cashew (钱小满) v1.0 Server (Java 21 + Spring Boot 4.1.4)
FROM eclipse-temurin:21-jdk-jammy AS builder
WORKDIR /build

COPY .mvn/ .mvn/
COPY mvnw pom.xml ./
RUN chmod +x mvnw && ./mvnw -B dependency:go-offline

COPY src/ src/
RUN ./mvnw -B package -DskipTests

FROM eclipse-temurin:21-jre-jammy AS runtime
WORKDIR /app

ENV TZ=Asia/Shanghai

RUN groupadd --system cashew && useradd --system --gid cashew cashew
COPY --from=builder /build/target/cashew-server-*.jar /app/cashew-server.jar
RUN chown -R cashew:cashew /app

USER cashew
EXPOSE 8080

ENTRYPOINT ["java", "-jar", "/app/cashew-server.jar"]
