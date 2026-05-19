-- 1. TAO DATABASE VA CAC BANG
CREATE DATABASE IF NOT EXISTS social_network_db;
USE social_network_db;

DROP TABLE IF EXISTS post_logs;
DROP TABLE IF EXISTS likes;
DROP TABLE IF EXISTS comments;
DROP TABLE IF EXISTS friends;
DROP TABLE IF EXISTS posts;
DROP TABLE IF EXISTS users;

CREATE TABLE users (
    user_id INT PRIMARY KEY AUTO_INCREMENT,
    username VARCHAR(50) NOT NULL UNIQUE,
    password VARCHAR(255) NOT NULL,
    email VARCHAR(100) NOT NULL UNIQUE,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE posts (
    post_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT NOT NULL,
    content TEXT NOT NULL,
    like_count INT DEFAULT 0,
    comment_count INT DEFAULT 0,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id)
);

-- Index Full-Text search cho post content
ALTER TABLE posts ADD FULLTEXT INDEX idx_posts_content (content);

CREATE TABLE comments (
    comment_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT NOT NULL,
    user_id INT NOT NULL,
    content TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (post_id) REFERENCES posts(post_id),
    FOREIGN KEY (user_id) REFERENCES users(user_id)
);

CREATE TABLE likes (
    user_id INT NOT NULL,
    post_id INT NOT NULL,
    PRIMARY KEY (user_id, post_id),
    FOREIGN KEY (user_id) REFERENCES users(user_id),
    FOREIGN KEY (post_id) REFERENCES posts(post_id)
);

CREATE TABLE friends (
    user_id INT NOT NULL,
    friend_id INT NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'pending',
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, friend_id),
    FOREIGN KEY (user_id) REFERENCES users(user_id),
    FOREIGN KEY (friend_id) REFERENCES users(user_id)
);

CREATE TABLE post_logs (
    log_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT NOT NULL,
    post_content TEXT NOT NULL,
    deleted_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

-- 2. DATA MAU DE TEST
INSERT INTO users (username, password, email) VALUES
('gia_han_01', 'pass123', 'giahan01@example.com'),
('quoc_anh_02', 'pass456', 'quocanh02@example.com'),
('phuong_thao_03', 'pass789', 'phuongthao03@example.com'),
('user_moi_04', 'pass000', 'moi04@example.com');

INSERT INTO posts (user_id, content) VALUES
(1, 'Hoc ve Trigger va Transaction trong MySQL'),
(2, 'Chia se tai lieu thiet ke database layer'),
(3, 'Thoi tiet hom nay that dep');


-- 3. VIET CODE THEO YEU CAU DE BAI

-- Chuc nang 1: View ho so an toan (an pass)
CREATE OR REPLACE VIEW view_user_info AS
SELECT user_id, username, email, created_at
FROM users;


-- Chuc nang 2: Dang ky va check trung email, username
DROP PROCEDURE IF EXISTS sp_add_user;
DELIMITER $$
CREATE PROCEDURE sp_add_user (
    IN p_username VARCHAR(50),
    IN p_password VARCHAR(255),
    IN p_email VARCHAR(100)
)
BEGIN
    IF EXISTS (SELECT 1 FROM users WHERE username = p_username) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ten tai khoan da ton tai';
    ELSEIF EXISTS (SELECT 1 FROM users WHERE email = p_email) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Email nay da duoc dang ky';
    ELSE
        INSERT INTO users (username, password, email) VALUES (p_username, p_password, p_email);
    END IF;
END $$
DELIMITER ;


-- Chuc nang 3: Auto dem tuong tac (Trigger insert/delete)
DROP TRIGGER IF EXISTS tg_after_like_insert;
DELIMITER $$
CREATE TRIGGER tg_after_like_insert
AFTER INSERT ON likes
FOR EACH ROW
BEGIN
    UPDATE posts SET like_count = like_count + 1 WHERE post_id = NEW.post_id;
END $$
DELIMITER ;

DROP TRIGGER IF EXISTS tg_after_like_delete;
DELIMITER $$
CREATE TRIGGER tg_after_like_delete
AFTER DELETE ON likes
FOR EACH ROW
BEGIN
    UPDATE posts 
    SET like_count = IF(like_count > 0, like_count - 1, 0) 
    WHERE post_id = OLD.post_id;
END $$
DELIMITER ;

DROP TRIGGER IF EXISTS tg_after_comment_insert;
DELIMITER $$
CREATE TRIGGER tg_after_comment_insert
AFTER INSERT ON comments
FOR EACH ROW
BEGIN
    UPDATE posts SET comment_count = comment_count + 1 WHERE post_id = NEW.post_id;
END $$
DELIMITER ;

DROP TRIGGER IF EXISTS tg_after_comment_delete;
DELIMITER $$
CREATE TRIGGER tg_after_comment_delete
AFTER DELETE ON comments
FOR EACH ROW
BEGIN
    UPDATE posts 
    SET comment_count = IF(comment_count > 0, comment_count - 1, 0) 
    WHERE post_id = OLD.post_id;
END $$
DELIMITER ;


-- Chuc nang 4: Thong ke hoat dong user bang LEFT JOIN
DROP PROCEDURE IF EXISTS sp_user_activity_report;
DELIMITER $$
CREATE PROCEDURE sp_user_activity_report ()
BEGIN
    SELECT 
        u.user_id,
        u.username,
        COUNT(DISTINCT p.post_id) AS total_posts,
        COUNT(DISTINCT l.post_id) AS total_likes_given,
        COUNT(DISTINCT c.comment_id) AS total_comments_written
    FROM users u
    LEFT JOIN posts p ON u.user_id = p.user_id
    LEFT JOIN likes l ON u.user_id = l.user_id
    LEFT JOIN comments c ON u.user_id = c.user_id
    GROUP BY u.user_id, u.username;
END $$
DELIMITER ;


-- Chuc nang 5: Xoa tai khoan dung Transaction thu cong (khong dung CASCADE)
DROP PROCEDURE IF EXISTS sp_delete_user;
DELIMITER $$
CREATE PROCEDURE sp_delete_user (
    IN p_user_id INT
)
BEGIN
    -- Neu dinh loi SQL thi tu dong ROLLBACK luon
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Loi he thong, da tu dong rollback';
    END;

    START TRANSACTION;

    -- Xoa tu bang con nguoc len bang cha
    DELETE FROM likes WHERE user_id = p_user_id OR post_id IN (SELECT post_id FROM posts WHERE user_id = p_user_id);
    DELETE FROM comments WHERE user_id = p_user_id OR post_id IN (SELECT post_id FROM posts WHERE user_id = p_user_id);
    DELETE FROM friends WHERE user_id = p_user_id OR friend_id = p_user_id;
    DELETE FROM posts WHERE user_id = p_user_id;
    DELETE FROM users WHERE user_id = p_user_id;

    COMMIT;
END $$
DELIMITER ;


-- Chuc nang 6: Check loi khi gui ket ban
DROP TRIGGER IF EXISTS tg_before_friend_insert;
DELIMITER $$
CREATE TRIGGER tg_before_friend_insert
BEFORE INSERT ON friends
FOR EACH ROW
BEGIN
    -- Tu ket ban chinh minh
    IF NEW.user_id = NEW.friend_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khong duoc tu ket ban voi chinh minh';
        
    -- Loi trung lap loi moi
    ELSEIF EXISTS (SELECT 1 FROM friends WHERE user_id = NEW.user_id AND friend_id = NEW.friend_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Loi moi ket ban da ton tai';
        
    -- Loi moi dao chieu nguoc lai dang pending
    ELSEIF EXISTS (SELECT 1 FROM friends WHERE user_id = NEW.friend_id AND friend_id = NEW.user_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Nguoi nay da gui loi moi cho ban truoc do';
    END IF;
END $$
DELIMITER ;


-- Yeu cau mo rong: Audit log luu vet khi post bi xoa vinh vien
DROP TRIGGER IF EXISTS tg_after_post_delete;
DELIMITER $$
CREATE TRIGGER tg_after_post_delete
AFTER DELETE ON posts
FOR EACH ROW
BEGIN
    INSERT INTO post_logs (post_id, post_content, deleted_at)
    VALUES (OLD.post_id, OLD.content, NOW());
END $$
DELIMITER ;


-- 4. DOAN CODE TRANH TRANH DE TEST DULIEU
SELECT * FROM view_user_info;

INSERT INTO likes (user_id, post_id) VALUES (2, 1), (3, 1);
INSERT INTO comments (post_id, user_id, content) VALUES (1, 2, 'Bai viet hay');
SELECT post_id, content, like_count, comment_count FROM posts WHERE post_id = 1;

CALL sp_user_activity_report();

CALL sp_delete_user(1);
SELECT * FROM users WHERE user_id = 1;
SELECT * FROM post_logs;