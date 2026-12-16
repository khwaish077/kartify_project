
CREATE DATABASE IF NOT EXISTS KARTIFY;

USE KARTIFY;

CREATE TABLE IF NOT EXISTS Customers (
    CustomerID INT AUTO_INCREMENT PRIMARY KEY,
    Name VARCHAR(100) NOT NULL,
    Email VARCHAR(255) UNIQUE NOT NULL,
    Street VARCHAR(150),
    City VARCHAR(80),
    State VARCHAR(80),
    ZipCode VARCHAR(15)
);

USE KARTIFY;

-- 1. Customers
CREATE TABLE IF NOT EXISTS Customers (
    CustomerID INT AUTO_INCREMENT PRIMARY KEY,
    Name VARCHAR(100) NOT NULL,
    Email VARCHAR(255) NOT NULL UNIQUE,
    Street VARCHAR(150),
    City VARCHAR(80),
    State VARCHAR(80),
    ZipCode VARCHAR(15)
);

-- 2. CustomerPhone
CREATE TABLE IF NOT EXISTS CustomerPhone (
    CustomerID INT NOT NULL,
    PhoneNumber VARCHAR(20) NOT NULL,
    PRIMARY KEY (CustomerID, PhoneNumber),
    FOREIGN KEY (CustomerID)
        REFERENCES Customers(CustomerID)
        ON DELETE CASCADE
);

-- 3. Categories
CREATE TABLE IF NOT EXISTS Categories (
    CategoryID INT AUTO_INCREMENT PRIMARY KEY,
    CategoryName VARCHAR(100) NOT NULL UNIQUE
);

-- 4. Products
CREATE TABLE IF NOT EXISTS Products (
    ProductID INT AUTO_INCREMENT PRIMARY KEY,
    Title VARCHAR(200) NOT NULL,
    Price DECIMAL(10,2) NOT NULL CHECK (Price > 0),
    CategoryID INT NOT NULL,
    StockQuantity INT NOT NULL CHECK (StockQuantity >= 0),
    FOREIGN KEY (CategoryID)
        REFERENCES Categories(CategoryID)
        ON DELETE RESTRICT
);

-- 5. Orders
CREATE TABLE IF NOT EXISTS Orders (
    OrderID INT AUTO_INCREMENT PRIMARY KEY,
    CustomerID INT NOT NULL,
    OrderDate DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    TotalAmount DECIMAL(12,2) NOT NULL CHECK (TotalAmount >= 0),
    OrderStatus VARCHAR(20) NOT NULL
        CHECK (OrderStatus IN (
            'Pending','Processing','Shipped',
            'Completed','Cancelled'
        )),
    FOREIGN KEY (CustomerID)
        REFERENCES Customers(CustomerID)
);

-- 6. OrderItem
CREATE TABLE IF NOT EXISTS OrderItem (
    OrderID INT NOT NULL,
    ItemSeqNo INT NOT NULL CHECK (ItemSeqNo > 0),
    ProductID INT NOT NULL,
    Quantity INT NOT NULL CHECK (Quantity > 0),
    UnitPrice DECIMAL(10,2) NOT NULL CHECK (UnitPrice > 0),
    Subtotal DECIMAL(12,2) NOT NULL CHECK (Subtotal >= 0),
    PRIMARY KEY (OrderID, ItemSeqNo),
    FOREIGN KEY (OrderID)
        REFERENCES Orders(OrderID) ON DELETE CASCADE,
    FOREIGN KEY (ProductID)
        REFERENCES Products(ProductID)
);

-- 7. Reviews
CREATE TABLE IF NOT EXISTS Reviews (
    CustomerID INT NOT NULL,
    ProductID INT NOT NULL,
    Rating TINYINT NOT NULL CHECK (Rating BETWEEN 1 AND 5),
    ReviewText TEXT,
    ReviewDate DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (CustomerID, ProductID),
    FOREIGN KEY (CustomerID)
        REFERENCES Customers(CustomerID) ON DELETE CASCADE,
    FOREIGN KEY (ProductID)
        REFERENCES Products(ProductID) ON DELETE CASCADE
);

-- 8. ShoppingCart
CREATE TABLE IF NOT EXISTS ShoppingCart (
    CartID INT AUTO_INCREMENT PRIMARY KEY,
    CustomerID INT NOT NULL UNIQUE,
    CreatedAt DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CartStatus VARCHAR(20) NOT NULL
        CHECK (CartStatus IN ('Active','CheckedOut','Abandoned')),
    FOREIGN KEY (CustomerID)
        REFERENCES Customers(CustomerID) ON DELETE CASCADE
);
INSERT INTO Customers (CustomerID, Name, Email, City, State)
VALUES (1,'Aarav Sharma','aarav@example.com','Delhi','Delhi'),
       (2,'Meera Singh','meera@example.com','Jaipur','Rajasthan');

INSERT INTO CustomerPhone VALUES
(1,'9876500001'), (1,'9876500002'), (2,'9876500003');

INSERT INTO Categories VALUES (1,'Electronics'), (2,'Fashion');

INSERT INTO Products (ProductID,Title,Price,CategoryID,StockQuantity)
VALUES (101,'Wireless Mouse',799.00,1,40),
       (102,'Cotton T-Shirt',499.00,2,75);

INSERT INTO Orders (OrderID,CustomerID,TotalAmount,OrderStatus)
VALUES (5001,1,1598.00,'Processing');

INSERT INTO OrderItem VALUES
(5001,1,101,2,799.00,1598.00);

INSERT INTO Reviews (CustomerID,ProductID,Rating,ReviewText)
VALUES (1,101,5,'Works very well.');

INSERT INTO ShoppingCart (CartID,CustomerID,CartStatus)
VALUES (7001,2,'Active');
SHOW TABLES;
DESCRIBE Customers;
DESCRIBE OrderItem;

-- Customer orders and their line items
SELECT c.Name, o.OrderID, o.OrderStatus,
       oi.ItemSeqNo, p.Title, oi.Quantity, oi.Subtotal
FROM Customers c
JOIN Orders o ON o.CustomerID = c.CustomerID
JOIN OrderItem oi ON oi.OrderID = o.OrderID
JOIN Products p ON p.ProductID = oi.ProductID;

-- Product category mapping
SELECT p.Title, cat.CategoryName, p.Price
FROM Products p
JOIN Categories cat ON cat.CategoryID = p.CategoryID;

-- Reviews with customer and product details
SELECT c.Name, p.Title, r.Rating, r.ReviewText
FROM Reviews r
JOIN Customers c ON c.CustomerID = r.CustomerID
JOIN Products p ON p.ProductID = r.ProductID;

-- Cart owner
SELECT c.Name, sc.CartID, sc.CartStatus
FROM ShoppingCart sc
JOIN Customers c ON c.CustomerID = sc.CustomerID;

DELIMITER //

CREATE PROCEDURE cursor_customer_order_summary()
BEGIN
    DECLARE v_done INT DEFAULT 0;
    DECLARE v_customer_id INT;
    DECLARE v_name VARCHAR(100);
    DECLARE v_order_count INT;
    DECLARE v_total_spend DECIMAL(12,2);

    DECLARE cur_customer CURSOR FOR
        SELECT c.CustomerID, c.Name,
               COUNT(o.OrderID),
               COALESCE(SUM(o.TotalAmount), 0)
        FROM Customers c
        LEFT JOIN Orders o
            ON o.CustomerID = c.CustomerID
        GROUP BY c.CustomerID, c.Name
        ORDER BY c.CustomerID;

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET v_done = 1;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        DROP TEMPORARY TABLE IF EXISTS tmp_customer_summary;
        RESIGNAL;
    END;

    CREATE TEMPORARY TABLE tmp_customer_summary (
        CustomerID INT,
        CustomerName VARCHAR(100),
        OrderCount INT,
        TotalSpend DECIMAL(12,2)
    );

    OPEN cur_customer;

    read_loop: LOOP

        FETCH cur_customer INTO
            v_customer_id,
            v_name,
            v_order_count,
            v_total_spend;

        IF v_done = 1 THEN
            LEAVE read_loop;
        END IF;

        INSERT INTO tmp_customer_summary
        VALUES (
            v_customer_id,
            v_name,
            v_order_count,
            v_total_spend
        );

    END LOOP;

    CLOSE cur_customer;

    SELECT * FROM tmp_customer_summary
    ORDER BY CustomerID;

    DROP TEMPORARY TABLE tmp_customer_summary;

END //

DELIMITER ;


DELIMITER //

DROP PROCEDURE IF EXISTS cursor_low_stock_products //

CREATE PROCEDURE cursor_low_stock_products(IN p_threshold INT)
BEGIN
    DECLARE v_done INT DEFAULT 0;
    DECLARE v_product_id INT;
    DECLARE v_title VARCHAR(200);
    DECLARE v_stock INT;

    DECLARE cur_stock CURSOR FOR
        SELECT ProductID, Title, StockQuantity
        FROM Products
        WHERE StockQuantity <= p_threshold
        ORDER BY StockQuantity, ProductID;

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET v_done = 1;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        DROP TEMPORARY TABLE IF EXISTS tmp_low_stock;
        RESIGNAL;
    END;

    IF p_threshold < 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Stock threshold cannot be negative';
    END IF;

    CREATE TEMPORARY TABLE tmp_low_stock (
        ProductID INT,
        ProductTitle VARCHAR(200),
        StockQuantity INT
    );

    OPEN cur_stock;

    stock_loop: LOOP
        FETCH cur_stock INTO v_product_id, v_title, v_stock;

        IF v_done = 1 THEN
            LEAVE stock_loop;
        END IF;

        INSERT INTO tmp_low_stock
        VALUES (v_product_id, v_title, v_stock);
    END LOOP;

    CLOSE cur_stock;

    SELECT * FROM tmp_low_stock
    ORDER BY StockQuantity, ProductID;

    DROP TEMPORARY TABLE tmp_low_stock;

END //

DELIMITER ;


DELIMITER //

DROP PROCEDURE IF EXISTS sp_recalculate_order_total //

CREATE PROCEDURE sp_recalculate_order_total(IN p_order_id INT)
BEGIN
    DECLARE v_exists INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT COUNT(*) INTO v_exists
    FROM Orders
    WHERE OrderID = p_order_id;

    IF v_exists = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Order ID does not exist';
    END IF;

    UPDATE Orders
    SET TotalAmount = (
        SELECT COALESCE(SUM(Subtotal), 0)
        FROM OrderItem
        WHERE OrderID = p_order_id
    )
    WHERE OrderID = p_order_id;

    COMMIT;

END //

DELIMITER ;


DELIMITER //

DROP PROCEDURE IF EXISTS sp_update_order_status //

CREATE PROCEDURE sp_update_order_status(
    IN p_order_id INT,
    IN p_new_status VARCHAR(20)
)
BEGIN
    DECLARE v_exists INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    IF p_new_status IS NULL OR p_new_status NOT IN
       ('Pending', 'Processing', 'Shipped', 'Completed', 'Cancelled') THEN

        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Invalid order status';
    END IF;

    SELECT COUNT(*) INTO v_exists
    FROM Orders
    WHERE OrderID = p_order_id;

    IF v_exists = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Order ID does not exist';
    END IF;

    UPDATE Orders
    SET OrderStatus = p_new_status
    WHERE OrderID = p_order_id;

    COMMIT;

END //

DELIMITER ;


USE kartify;

DROP FUNCTION IF EXISTS fn_line_subtotal;

DELIMITER //

CREATE FUNCTION fn_line_subtotal(
    p_quantity INT,
    p_unit_price DECIMAL(10,2)
)
RETURNS DECIMAL(12,2)
DETERMINISTIC
NO SQL
BEGIN

    IF p_quantity IS NULL OR p_quantity <= 0
       OR p_unit_price IS NULL OR p_unit_price <= 0 THEN

        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Quantity and unit price must be positive';

    END IF;

    RETURN ROUND(p_quantity * p_unit_price, 2);

END //

DELIMITER ;


DELIMITER //

CREATE FUNCTION fn_customer_completed_spend(
    p_customer_id INT
)
RETURNS DECIMAL(12,2)
READS SQL DATA
BEGIN
    DECLARE v_exists INT DEFAULT 0;
    DECLARE v_total DECIMAL(12,2) DEFAULT 0.00;

    SELECT COUNT(*) INTO v_exists
    FROM Customers
    WHERE CustomerID = p_customer_id;

    IF v_exists = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Customer ID does not exist';
    END IF;

    SELECT COALESCE(SUM(TotalAmount), 0)
    INTO v_total
    FROM Orders
    WHERE CustomerID = p_customer_id
      AND OrderStatus = 'Completed';

    RETURN v_total;
END //

DELIMITER ;


DELIMITER //

CREATE TRIGGER trg_orderitem_before_insert
BEFORE INSERT ON OrderItem
FOR EACH ROW
BEGIN
    DECLARE v_stock INT DEFAULT NULL;

    IF NEW.Quantity IS NULL OR NEW.Quantity <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Order quantity must be positive';
    END IF;

    IF NEW.UnitPrice IS NULL OR NEW.UnitPrice <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Unit price must be positive';
    END IF;

    SELECT StockQuantity INTO v_stock
    FROM Products
    WHERE ProductID = NEW.ProductID;

    IF v_stock IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Product does not exist';
    END IF;

    IF v_stock < NEW.Quantity THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Insufficient product stock';
    END IF;

    SET NEW.Subtotal = ROUND(NEW.Quantity * NEW.UnitPrice, 2);

END //

DELIMITER ;


DELIMITER //

CREATE TRIGGER trg_orderitem_after_update
AFTER UPDATE ON OrderItem
FOR EACH ROW
BEGIN

    UPDATE Orders
    SET TotalAmount = (
        SELECT COALESCE(SUM(Subtotal), 0)
        FROM OrderItem
        WHERE OrderID = OLD.OrderID
    )
    WHERE OrderID = OLD.OrderID;

    IF NEW.OrderID <> OLD.OrderID THEN

        UPDATE Orders
        SET TotalAmount = (
            SELECT COALESCE(SUM(Subtotal), 0)
            FROM OrderItem
            WHERE OrderID = NEW.OrderID
        )
        WHERE OrderID = NEW.OrderID;

    END IF;

END //

DELIMITER ;

