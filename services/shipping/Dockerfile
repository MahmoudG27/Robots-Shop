# Build stage
FROM maven:3.9-eclipse-temurin-21 AS build

WORKDIR /build
COPY pom.xml .
RUN mvn -B dependency:go-offline

COPY src ./src
# Tests run here (repository queries against in-memory H2), so a broken
# JPA/Hibernate mapping fails the image build instead of failing in AKS
RUN mvn -B package

# Runtime stage
FROM eclipse-temurin:21-jre-alpine

RUN addgroup -S appgroup && adduser -S appuser -G appgroup

WORKDIR /opt/shipping

# Container-aware heap sizing. (TieredStopAtLevel=1 was removed: it speeds up
# startup but caps a long-running service at C1-compiled performance.)
ENV JAVA_OPTS="-XX:MaxRAMPercentage=75.0"

COPY --from=build /build/target/*.jar app.jar

EXPOSE 8080

USER appuser

# exec: java becomes PID 1 and receives SIGTERM directly (graceful shutdown)
ENTRYPOINT ["sh", "-c", "exec java $JAVA_OPTS -jar app.jar"]
