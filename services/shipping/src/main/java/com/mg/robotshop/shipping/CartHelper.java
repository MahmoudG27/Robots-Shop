package com.mg.robotshop.shipping;

import java.io.IOException;
import java.nio.charset.StandardCharsets;

import jakarta.annotation.PreDestroy;

import org.apache.http.client.config.RequestConfig;
import org.apache.http.client.methods.CloseableHttpResponse;
import org.apache.http.client.methods.HttpPost;
import org.apache.http.entity.ContentType;
import org.apache.http.entity.StringEntity;
import org.apache.http.impl.client.CloseableHttpClient;
import org.apache.http.impl.client.HttpClients;
import org.apache.http.impl.conn.PoolingHttpClientConnectionManager;
import org.apache.http.util.EntityUtils;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.server.ResponseStatusException;

/**
 * Client for the cart service. One pooled HttpClient is shared by all
 * requests (previously a new client — and new TCP connection — per request).
 */
@Component
public class CartHelper {

    private static final Logger logger = LoggerFactory.getLogger(CartHelper.class);

    private final String baseUrl;
    private final CloseableHttpClient client;

    public CartHelper(@Value("${CART_ENDPOINT:cart}") String cartEndpoint) {
        this.baseUrl = "http://" + cartEndpoint + ":8080/shipping/";

        PoolingHttpClientConnectionManager pool = new PoolingHttpClientConnectionManager();
        pool.setMaxTotal(50);
        pool.setDefaultMaxPerRoute(50);

        RequestConfig config = RequestConfig.custom()
                .setConnectionRequestTimeout(2000)
                .setConnectTimeout(5000)
                .setSocketTimeout(5000)
                .build();

        this.client = HttpClients.custom()
                .setConnectionManager(pool)
                .setDefaultRequestConfig(config)
                .build();
    }

    /**
     * Posts shipping info to the cart and returns the updated cart JSON.
     * Maps cart errors to proper HTTP statuses instead of swallowing them.
     */
    public String addToCart(String id, String data) {
        HttpPost post = new HttpPost(baseUrl + id);
        post.setEntity(new StringEntity(data, ContentType.APPLICATION_JSON));

        try (CloseableHttpResponse res = client.execute(post)) {
            int status = res.getStatusLine().getStatusCode();
            String body = res.getEntity() != null
                    ? EntityUtils.toString(res.getEntity(), StandardCharsets.UTF_8)
                    : "";

            if (status == 200) {
                return body;
            }
            if (status == 404) {
                throw new ResponseStatusException(HttpStatus.NOT_FOUND, "cart not found");
            }

            logger.warn("Cart service returned {}: {}", status, body);
            throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "cart service error");
        } catch (IOException e) {
            logger.error("Error calling cart service", e);
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "cart service unavailable");
        }
    }

    @PreDestroy
    public void close() throws IOException {
        client.close();
    }
}
