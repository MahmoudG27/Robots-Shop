package com.mg.robotshop.shipping;

import java.sql.Connection;
import java.sql.SQLException;
import javax.sql.DataSource;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.datasource.AbstractDataSource;
import org.springframework.retry.support.RetryTemplate;

/**
 * Wraps the real DataSource and retries getConnection() on SQLException.
 *
 * Retry is done with an explicit RetryTemplate rather than @Retryable: this
 * object is created with `new` in a BeanPostProcessor, so it is never proxied
 * and @Retryable annotations on it would be silently ignored.
 */
class RetryableDataSource extends AbstractDataSource implements AutoCloseable {

    private static final Logger logger = LoggerFactory.getLogger(RetryableDataSource.class);

    private final DataSource delegate;
    private final RetryTemplate retryTemplate;

    RetryableDataSource(DataSource delegate) {
        this.delegate = delegate;
        this.retryTemplate = RetryTemplate.builder()
                .maxAttempts(3)
                .fixedBackoff(2000)
                .retryOn(SQLException.class)
                .build();
    }

    @Override
    public Connection getConnection() throws SQLException {
        return retryTemplate.execute(ctx -> {
            if (ctx.getRetryCount() > 0) {
                logger.warn("Retrying DB connection (attempt {})", ctx.getRetryCount() + 1);
            }
            return delegate.getConnection();
        });
    }

    @Override
    public Connection getConnection(String username, String password) throws SQLException {
        return retryTemplate.execute(ctx -> delegate.getConnection(username, password));
    }

    // Let Spring Boot / actuator see the underlying pool (e.g. Hikari metrics).
    @Override
    @SuppressWarnings("unchecked")
    public <T> T unwrap(Class<T> iface) throws SQLException {
        if (iface.isInstance(this)) {
            return (T) this;
        }
        if (iface.isInstance(delegate)) {
            return (T) delegate;
        }
        return delegate.unwrap(iface);
    }

    @Override
    public boolean isWrapperFor(Class<?> iface) throws SQLException {
        return iface.isInstance(this) || iface.isInstance(delegate) || delegate.isWrapperFor(iface);
    }

    // Spring infers "close" as the destroy method; forward it so the pool shuts down.
    @Override
    public void close() throws Exception {
        if (delegate instanceof AutoCloseable) {
            ((AutoCloseable) delegate).close();
        }
    }
}
