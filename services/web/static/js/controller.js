(function(angular) {
    'use strict';

    var robotshop = angular.module('robotshop', ['ngRoute'])

    // Share user between controllers
    robotshop.factory('currentUser', function() {
        var data = {
            uniqueid: '',
            user: {},
            cart: {
                total: 0
            }
        };

        return data;
    });

    // Session = the httpOnly cookies set by the user service (rs_access JWT +
    // rs_refresh). JavaScript never sees the tokens; it only asks the server
    // who the current session is.
    robotshop.factory('session', function($http, currentUser) {
        var pending = null;

        function apply(data) {
            currentUser.uniqueid = data.uuid;
            currentUser.user = data.user || {};
        }

        function loadCart() {
            return $http.get('/api/cart/cart/' + encodeURIComponent(currentUser.uniqueid)).then((res) => {
                currentUser.cart = res.data;
            }).catch(() => {
                // 404 = no cart yet
                currentUser.cart = { total: 0, items: [] };
            });
        }

        return {
            // one request even when several controllers ask at the same time
            load: function(force) {
                if (!pending || force) {
                    pending = $http.get('/api/user/uniqueid').then((res) => {
                        apply(res.data);
                    }).catch((e) => {
                        pending = null;
                        throw e;
                    });
                }
                // resolve to the state now (login/logout may have changed it
                // since the first load)
                return pending.then(() => ({
                    uuid: currentUser.uniqueid,
                    user: currentUser.user
                }));
            },
            apply: apply,
            loadCart: loadCart
        };
    });

    // Access tokens live 15 minutes. On a 401 from a protected API, rotate the
    // session with the refresh cookie once and replay the request; if that
    // fails too the session is over, so start a fresh guest session.
    robotshop.factory('authInterceptor', function($q, $injector) {
        var refreshing = null;
        var noRetry = /^\/api\/user\/(login|register|logout|uniqueid|auth\/)/;

        return {
            responseError: function(rejection) {
                var config = rejection.config || {};
                if (rejection.status !== 401 || config.authRetried || noRetry.test(config.url || '')) {
                    return $q.reject(rejection);
                }

                var $http = $injector.get('$http');
                if (!refreshing) {
                    refreshing = $http.post('/api/user/auth/refresh', {}).then((res) => {
                        $injector.get('session').apply(res.data);
                    }).finally(() => {
                        refreshing = null;
                    });
                }

                return refreshing.then(() => {
                    config.authRetried = true;
                    return $http(config);
                }, () => {
                    var session = $injector.get('session');
                    session.load(true).then(session.loadCart);
                    return $q.reject(rejection);
                });
            }
        };
    });

    robotshop.config(['$httpProvider', ($httpProvider) => {
        $httpProvider.interceptors.push('authInterceptor');
    }]);

    robotshop.config(['$routeProvider', '$locationProvider', ($routeProvider, $locationProvider) => {
        $routeProvider.when('/', {
            templateUrl: 'splash.html',
            controller: 'shopform'
        }).when('/search/:text', {
            templateUrl: 'search.html',
            controller: 'searchform'
        }).when('/product/:sku', {
            templateUrl: 'product.html',
            controller: 'productform'
        }).when('/login', {
            templateUrl: 'login.html',
            controller: 'loginform'
        }).when('/cart', {
            templateUrl: 'cart.html',
            controller: 'cartform'
        }).when('/shipping', {
            templateUrl: 'shipping.html',
            controller: 'shipform'
        }).when('/payment', {
            templateUrl: 'payment.html',
            controller: 'paymentform'
        }).otherwise({
            redirectTo: '/'
        });

        // needed for URL rewrite hash
        $locationProvider.html5Mode(true);
    }]);

    // clear template fragment cache, development
    // TODO - disable this later
    robotshop.run(function($rootScope, $templateCache) {
        $rootScope.$on('$viewContentLoaded', function() {
            console.log('>>> clearing cache');
            $templateCache.removeAll();
        });

        // Instana EUM
        // may not be loaded so check for ineum object
        $rootScope.$on('$routeChangeSuccess', (event, next, current) => {
            if(typeof ineum !== 'undefined') {
                //console.log('route change', event, next, current);
                ineum('page', next.loadedTemplateUrl);
            }
        });
    });

    robotshop.controller('shopform', function($scope, $http, $location, currentUser, session) {
        $scope.data = {};

        $scope.data.uniqueid = 'foo';
        $scope.data.categories = [];
        $scope.data.products = {};
        $scope.data.searchText = '';
        // empty cart
        $scope.data.cart = {
            total: 0
        };

        $scope.getProducts = function(category) {
            if($scope.data.products[category]) {
                $scope.data.products[category] = null;
            } else {
                $http({
                    url: '/api/catalogue/products/' + category,
                    method: 'GET'
                }).then((res) => {
                    $scope.data.products[category] = res.data;
                }).catch((e) => {
                    console.log('ERROR', e);
                });
            }
        };

        $scope.search = function() {
            if($scope.data.searchText) {
                $location.url('/search/' + $scope.data.searchText);
                $scope.data.searchText = '';
            }
        };

        function getCategories() {
            $http({
                url: '/api/catalogue/categories',
                method: 'GET'
            }).then((res) => {
                $scope.data.categories = res.data;
                console.log('categories loaded');
            }).catch((e) => {
                console.log('ERROR', e);
            });
        }

        // init
        console.log('shopform starting...');
        getCategories();
        if(!currentUser.uniqueid) {
            // existing session (cookies survive a page reload) or a new guest one
            session.load().then((data) => {
                $scope.data.uniqueid = data.uuid;
                session.loadCart();
                // update metadata
                if(typeof ineum !== 'undefined') {
                    ineum('user', data.uuid);
                    ineum('meta', 'environment', 'production');
                    ineum('meta', 'variant', 'normal price');
                }
            }).catch((e) => {
                console.log('ERROR', e);
            });
        }
        
        // watch for login
        $scope.$watch(() => { return currentUser.uniqueid; }, (newVal, oldVal) => {
            if(newVal !== oldVal) {
                $scope.data.uniqueid = currentUser.uniqueid;
                if(typeof ineum !== 'undefined') {
                    if(! currentUser.uniqueid.startsWith('anonymous')) {
                        console.log('Setting user details', currentUser);
                        ineum('user', currentUser.uniqueid, currentUser.user.name, currentUser.user.email);
                    }
                }
            }
        });

        // watch for cart changes
        $scope.$watch(() => { return currentUser.cart.total; }, (newVal, oldVal) => {
            if(newVal !== oldVal) {
                $scope.data.cart = currentUser.cart;
            }
        });
    });

    robotshop.controller('searchform', function($scope, $http, $routeParams) {
        $scope.data = {};
        $scope.data.searchResults = [];

        function search(text) {
            if(text) {
                $http({
                    url: '/api/catalogue/search/' + text,
                    method: 'GET'
                }).then((res) => {
                    console.log('search results', res.data);
                    $scope.data.searchResults = res.data;
                }).catch((e) => {
                    console.log('ERROR', e);
                });
            }
        }

        var text = $routeParams.text;
        console.log('search init with', text);
        search(text);
    });

    robotshop.controller('productform', function($scope, $http, $routeParams, $timeout, currentUser) {
        $scope.data = {};
        $scope.data.message = ' ';
        $scope.data.product = {};
        $scope.data.rating = {};
        $scope.data.rating.avg_rating = 0;
        $scope.data.quantity = 1;

        $scope.addToCart = function() {
            var url = '/api/cart/add/' + currentUser.uniqueid + '/' + $scope.data.product.sku + '/' + $scope.data.quantity;
            console.log('addToCart', url);
            $http({
                url: url,
                method: 'GET'
            }).then((res) => {
                console.log('cart', res.data);
                currentUser.cart = res.data;
                $scope.data.message = 'Added to cart';
                $timeout(clearMessage, 3000);
            }).catch((e) => {
                console.log('ERROR', e);
                $scope.data.message = 'ERROR ' + e;
                $timeout(clearMessage, 3000);
            });
        };

        $scope.rateProduct = function(score) {
            console.log('rate product', $scope.data.product.sku, score);
            var url = '/api/ratings/api/rate/' + $scope.data.product.sku + '/' + score;
            $http({
                url: url,
                method: 'PUT'
            }).then((res) => {
                $scope.data.message = 'Thank you for your feedback';
                $timeout(clearMessage, 3000);
                loadRating($scope.data.product.sku);
            }).catch((e) => {
                console.log('ERROR', e);
            });
        };
        
        $scope.glowstan = function(vote, val) {
            console.log('glowstan', vote);
            var idx = vote;
            while(idx > 0) {
                document.getElementById('vote-' + idx).style.opacity = val;
                idx--;
            }
        };

        function loadProduct(sku) {
            $http({
                url: '/api/catalogue/product/' + sku,
                method: 'GET'
            }).then((res) => {
                $scope.data.product = res.data;
            }).catch((e) => {
                console.log('ERROR', e);
            });
        }

        function loadRating(sku) {
            $http({
                url: '/api/ratings/api/fetch/' + sku,
                method: 'GET'
            }).then((res) => {
                $scope.data.rating = res.data;
            }).catch((e) => {
                console.log('ERROR', e);
            });
        }

        function clearMessage() {
            console.log('clear message');
            $scope.data.message = ' ';
        }
        
        loadProduct($routeParams.sku);
        loadRating($routeParams.sku);
    });

    robotshop.controller('cartform', function($scope, $http, $location, currentUser, session) {
        $scope.data = {};
        $scope.data.cart = {};
        $scope.data.cart.total = 0;
        $scope.data.uniqueid = currentUser.uniqueid;

        $scope.buy = function() {
            $location.url('/shipping');
        };
        
        $scope.change = function(sku, qty) {
            // update the cart
            var url = '/api/cart/update/' + $scope.data.uniqueid + '/' + sku + '/' + qty;
            console.log('change', url);
            $http({
                url: url,
                method: 'GET'
            }).then((res) => {
                $scope.data.cart = res.data;
                currentUser.cart = res.data;
            }).catch((e) => {
                console.log('ERROR', e);
            });
        };

        function loadCart(id) {
            $http({
                url: '/api/cart/cart/' + id,
                method: 'GET'
            }).then((res) => {
                let cart = res.data;
                if (cart.items && cart.items.length > 0 && 
                    cart.items[cart.items.length - 1].sku === 'SHIP') {
                    $http({
                        url: '/api/cart/update/' + id + '/SHIP/0',
                        method: 'GET'
                    }).then((res) => {
                        currentUser.cart = res.data;
                        $scope.data.cart = res.data;
                    }).catch((e) => {
                        console.log('ERROR', e);
                    });
                } else {
                    $scope.data.cart = cart;
                }
            }).catch((e) => {
                console.log('ERROR', e);
            });
        }

        // on a direct load of /cart the session may not be known yet
        session.load().then((data) => {
            $scope.data.uniqueid = data.uuid;
            loadCart(data.uuid);
        });
        console.log('cart init');
    });

    robotshop.controller('shipform', function($scope, $http, $location, currentUser) {
        $scope.data = {};
        $scope.data.countries = [];
        $scope.data.selectedCountry = '';
        $scope.data.selectedLocation = '';
        $scope.data.disableCity = true;
        $scope.data.disableCalc = true;
        $scope.data.shipping = '';

        $scope.calcShipping = function() {
            let city = $scope.data.cityId;
            
            if(!city || city === 'undefined') {
                city = $scope.data.selectedLocation; 
            }

            if (city && city !== 'undefined') {
                $http.get('/api/shipping/calc/' + city).then((res) => {
                    $scope.data.shipping = res.data;
                    $scope.data.shipping.location = ($scope.data.selectedCountry.name || '') + ' ' + ($scope.data.selectedLocation || '');
                }).catch((err) => {
                    console.error("Calculation Error:", err);
                });
            } else {
                console.error("No city selected to calculate!");
            }
        };

        $scope.confirmShipping = function() {
            $http({
                url: '/api/shipping/confirm/' + currentUser.uniqueid,
                method: 'POST',
                data: $scope.data.shipping
            }).then((res) => {
                currentUser.cart = res.data;
                $location.url('/payment');
            });
        };

        $scope.countryChanged = function() {
            console.log('selected', $scope.data.selectedCountry);
            if($scope.data.selectedCountry) {
                $scope.data.disableCity = false;
            }
            $scope.data.selectedLocation = '';
            $scope.data.disableCalc = true;
            $scope.data.shipping = '';
        };

        // auto-complete
        var autoLocationInstance;
        var selectedLocation;
        $scope.data.cityId = null;

        function loadCodes() {
            $http({
                url: '/api/shipping/codes',
                method: 'GET'
            }).then((res) => {
                $scope.data.countries = res.data;
            }).catch((e) => {
                console.log('ERROR', e);
            });
        }
        
        function buildauto() {
            autoLocationInstance = new autoComplete({
                selector: 'input[id=location]',
                source: (term, suggest) => {
                    console.log('autocomplete', term);
                    $scope.data.disableCalc = true;
                    $http({
                        url: '/api/shipping/match/' + $scope.data.selectedCountry.code + '/' + encodeURIComponent(term),
                        method: 'GET'
                    }).then((res) => {
                        console.log('suggest', res.data);
                        suggest(res.data);
                    }).catch((e) => {
                        console.log('ERROR', e);
                    });
                },
                renderItem: (item, search) => {
                    console.log('render', item, search);
                    return '<div class="autocomplete-suggestion" data-id="' + item.id + '" loc-uuid="' + item.id + '" data-val="' + item.name + '">' + item.name + '</div>';
                },
                onSelect: (e, term, item) => {

                    const cityId = item.getAttribute('data-id') || item.getAttribute('loc-uuid');
                    const cityName = item.getAttribute('data-val') || term;

                    $scope.$apply(() => {
                        $scope.data.cityId = cityId;
                        $scope.data.selectedLocation = cityName;
                        
                        $scope.data.disableCalc = false;
                        $scope.data.shipping = '';
                        
                        console.log("Found ID:", cityId);
                    });
                }
            });
        }

        console.log('shipform init');
        loadCodes();
        buildauto();
    });

    robotshop.controller('paymentform', function($scope, $http, currentUser) {
        $scope.data = {};
        $scope.data.message = ' ';
        $scope.data.buttonDisabled = false;
        $scope.data.cont = false;
        
        $scope.data.cart = currentUser.cart;

        $scope.$watch(() => currentUser.uniqueid, (newVal) => {
            if (newVal) {
                $scope.data.uniqueid = newVal;
                $scope.data.cart = currentUser.cart;
            }
        });

        $scope.pay = function() {
            $scope.data.buttonDisabled = true;
            $http({
                url: '/api/payment/pay/' + $scope.data.uniqueid,
                method: 'POST',
                data: currentUser.cart 
            }).then((res) => {
                $scope.data.message = 'Order placed ' + res.data.orderid;
                currentUser.cart = { total: 0, items: [] };
                $scope.data.cart = currentUser.cart;
                $scope.data.cont = true;
            }).catch((e) => {
                $scope.data.message = 'ERROR placing order';
                $scope.data.buttonDisabled = false;
            });
        };
    });

    robotshop.controller('loginform', function($scope, $http, currentUser, session) {
        $scope.data = {};
        $scope.data.name = '';
        $scope.data.email = '';
        $scope.data.password = '';
        $scope.data.password2 = '';
        $scope.data.message = '';
        $scope.data.user = {};

        // the server set the session cookies and moved the guest cart to the
        // account; mirror that here
        function signedIn(user) {
            session.apply({ uuid: user.name, user: user });
            $scope.data.user = user;
            $scope.data.password = $scope.data.password2 = '';
            session.loadCart();
            loadHistory(user.name);
        }

        $scope.login = function() {
            $scope.data.message = '';
            $http({
                url: '/api/user/login',
                method: 'POST',
                data: {
                    name: $scope.data.name,
                    password: $scope.data.password
                }
            }).then((res) => {
                signedIn(res.data);
            }).catch((e) => {
                console.log('ERROR', e);
                $scope.data.message = 'ERROR ' + e.data;
                $scope.data.password = '';
            });
        };

        $scope.logout = function() {
            $http.post('/api/user/logout', {}).catch((e) => {
                console.log('ERROR', e);
            }).finally(() => {
                // cookies are gone: start a new guest session with an empty cart
                $scope.data.user = {};
                $scope.data.orderHistory = [];
                $scope.data.name = '';
                currentUser.cart = { total: 0, items: [] };
                session.load(true);
            });
        };

        $scope.register = function() {
            $scope.data.message = '';
            $scope.data.name = $scope.data.name.trim();
            $scope.data.email = $scope.data.email.trim();
            $scope.data.password = $scope.data.password.trim();
            $scope.data.password2 = $scope.data.password2.trim();
            // all fields complete
            if($scope.data.name && $scope.data.email && $scope.data.password && $scope.data.password2) {
                if($scope.data.password !== $scope.data.password2) {
                    $scope.data.message = 'Passwords do not match';
                    $scope.data.password = $scope.data.password2 = '';
                    return;
                }
            }
            $http({
                url: '/api/user/register',
                method: 'POST',
                data: {
                    name: $scope.data.name,
                    email: $scope.data.email,
                    password: $scope.data.password
                }
            }).then((res) => {
                signedIn(res.data);
            }).catch((e) => {
                console.log('ERROR', e);
                $scope.data.message = 'ERROR ' + e.data;
                $scope.data.password = $scope.data.password2 = '';
            });
        };

        function loadHistory(id) {
            $http({
                url: '/api/user/history/' + id,
                method: 'GET'
            }).then((res) => {
                console.log('history', res.data);
                $scope.data.orderHistory = res.data.history;
            }).catch((e) => {
                console.log('ERROR', e);
            });
        }

        console.log('loginform init');
        // on a direct load of /login the session may not be known yet
        session.load().then((data) => {
            if (data.user && data.user.name) {
                $scope.data.user = data.user;
                loadHistory(data.user.name);
            }
        });
    });

}) (window.angular);
