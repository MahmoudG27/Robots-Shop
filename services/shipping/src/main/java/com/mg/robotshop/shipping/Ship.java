package com.mg.robotshop.shipping;

/**
 * Bean to hold shipping information
 **/
public class Ship {
    private long cityId;
    private long distance;
    private double cost;
    private String location;

    public Ship() {
        this.distance = 0;
        this.cost = 0.0;
    }

    public Ship(long cityId, long distance, double cost, String location) {
        this.cityId = cityId;
        this.distance = distance;
        this.cost = cost;
        this.location = location;
    }

    public long getCityId() {
        return this.cityId;
    }

    public void setCityId(long cityId) {
        this.cityId = cityId;
    }

    public void setDistance(long distance) {
        this.distance = distance;
    }

    public void setCost(double cost) {
        this.cost = cost;
    }

    public long getDistance() {
        return this.distance;
    }

    public double getCost() {
        return this.cost;
    }

    public String getLocation() {
        return this.location;
    }

    public void setLocation(String location) {
        this.location = location;
    }

    @Override
    public String toString() {
        return String.format("City: %d Distance: %d Cost: %f Location: %s", cityId, distance, cost, location);
    }
}
