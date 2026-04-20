SHOW USER

SET SERVEROUTPUT ON SIZE 1000000;
 
-- Bang ghi log thay doi diem 
CREATE TABLE grade_audit_log (
    log_id       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    studentid    NUMBER(8)    NOT NULL,
    classid      NUMBER(8)    NOT NULL,
    grade_cu     NUMBER(3),
    grade_moi    NUMBER(3),
    thoi_gian    DATE         DEFAULT SYSDATE,
    nguoi_sua    VARCHAR2(30) DEFAULT USER
);
 
-- Bang thong ke diem theo lop 
CREATE TABLE class_grade_summary (
    classid        NUMBER(8) PRIMARY KEY,
    so_sv          NUMBER,
    diem_tb        NUMBER(5,2),
    diem_cao_nhat  NUMBER(3),
    diem_thap_nhat NUMBER(3),
    cap_nhat_luc   DATE
);
 
SHOW ERRORS;

-- PHAN 1: VIEW
-- 1.1. vw_course_summary

CREATE OR REPLACE VIEW vw_course_summary AS
SELECT
    c.courseno,
    c.description,
    c.cost,
    COUNT(DISTINCT cl.classid)   AS so_lop,
    COUNT(e.studentid)           AS tong_sv
FROM course c
LEFT JOIN class      cl ON c.courseno  = cl.courseno
LEFT JOIN enrollment e  ON cl.classid  = e.classid
GROUP BY c.courseno, c.description, c.cost
ORDER BY c.courseno;
 
SHOW ERRORS;
 
-- Kiem tra view:
SELECT * FROM vw_course_summary;
 
-- 1.2. vw_student_status

CREATE OR REPLACE VIEW vw_student_status AS
SELECT
    s.studentid,
    s.firstname || ' ' || s.lastname          AS ho_ten,
    COUNT(DISTINCT e.classid)                 AS so_lop_hoc,
    NVL(SUM(co.cost), 0)                      AS tong_hoc_phi,
    ROUND(AVG(e.finalgrade), 2)               AS diem_tb
FROM student s
LEFT JOIN enrollment e  ON s.studentid  = e.studentid
LEFT JOIN class      cl ON e.classid    = cl.classid
LEFT JOIN course     co ON cl.courseno  = co.courseno
GROUP BY s.studentid, s.firstname, s.lastname
ORDER BY s.studentid;
 
SHOW ERRORS;
 
-- Kiem tra view:
SELECT * FROM vw_student_status;
 
-- 1.3. vw_class_availability

CREATE OR REPLACE VIEW vw_class_availability AS
SELECT
    cl.classid,
    cl.courseno,
    co.description,
    i.firstname || ' ' || i.lastname          AS ten_giao_vien,
    cl.capacity,
    COUNT(e.studentid)                        AS so_da_dk,
    cl.capacity - COUNT(e.studentid)          AS cho_trong,
    CASE
        WHEN cl.capacity - COUNT(e.studentid) <= 0 THEN 'Het cho'
        WHEN cl.capacity - COUNT(e.studentid) <= 5 THEN 'Sap day'
        ELSE 'Con cho'
    END AS trang_thai
FROM class cl
JOIN course     co ON cl.courseno     = co.courseno
JOIN instructor i  ON cl.instructorid = i.instructorid
LEFT JOIN enrollment e ON cl.classid  = e.classid
GROUP BY cl.classid, cl.courseno, co.description,
         i.firstname, i.lastname, cl.capacity
ORDER BY cho_trong ASC;
 
SHOW ERRORS;
 
-- Kiem tra view:
    SELECT * FROM vw_class_availability;
 
 -- 1.4. vw_top_courses

CREATE OR REPLACE VIEW vw_top_courses AS
SELECT *
FROM (
    SELECT
        co.courseno,
        co.description,
        co.cost,
        COUNT(e.studentid)                                        AS tong_dk,
        RANK() OVER (ORDER BY COUNT(e.studentid) DESC)            AS hang
    FROM course co
    LEFT JOIN class      cl ON co.courseno = cl.courseno
    LEFT JOIN enrollment e  ON cl.classid  = e.classid
    GROUP BY co.courseno, co.description, co.cost
)
WHERE hang <= 5
ORDER BY hang
WITH READ ONLY;
 
SHOW ERRORS;
 
-- Kiem tra view:
SELECT * FROM vw_top_courses;
 
-- 1.5. vw_pending_enrollment

CREATE OR REPLACE VIEW vw_pending_enrollment AS
SELECT
    e.studentid,
    s.firstname || ' ' || s.lastname  AS ho_ten_sv,
    e.classid,
    co.description                    AS ten_mon,
    e.enrolldate,
    e.finalgrade
FROM enrollment e
JOIN student s  ON e.studentid = s.studentid
JOIN class   cl ON e.classid   = cl.classid
JOIN course  co ON cl.courseno = co.courseno
WHERE e.finalgrade IS NULL
WITH CHECK OPTION;
 
SHOW ERRORS;
 
-- Kiem tra view:
SELECT * FROM vw_pending_enrollment;
 
-- PHAN 2: STORED PROCEDURE 

-- 2.1. enroll_student(p_studentid, p_classid)

CREATE OR REPLACE PROCEDURE enroll_student (
    p_studentid IN enrollment.studentid%TYPE,
    p_classid   IN enrollment.classid%TYPE
)
IS
    v_check     NUMBER;
    v_capacity  NUMBER;
    v_so_da_dk  NUMBER;
    v_so_lop_sv NUMBER;
BEGIN
    -- 1. Kiem tra sinh vien ton tai
    SELECT COUNT(*) INTO v_check
    FROM student WHERE studentid = p_studentid;
    IF v_check = 0 THEN
        DBMS_OUTPUT.PUT_LINE('Loi: Sinh vien ' || p_studentid || ' khong ton tai!');
        RETURN;
    END IF;
 
    -- 2. Kiem tra lop ton tai
    SELECT COUNT(*) INTO v_check
    FROM class WHERE classid = p_classid;
    IF v_check = 0 THEN
        DBMS_OUTPUT.PUT_LINE('Loi: Lop ' || p_classid || ' khong ton tai!');
        RETURN;
    END IF;
 
    -- 3. Kiem tra con cho trong
    SELECT capacity INTO v_capacity FROM class WHERE classid = p_classid;
    SELECT COUNT(*) INTO v_so_da_dk FROM enrollment WHERE classid = p_classid;
    IF v_so_da_dk >= v_capacity THEN
        DBMS_OUTPUT.PUT_LINE('Loi: Lop ' || p_classid || ' da het cho! (' ||
                             v_so_da_dk || '/' || v_capacity || ')');
        RETURN;
    END IF;
 
    -- 4. Kiem tra SV chua dang ky lop nay
    SELECT COUNT(*) INTO v_check
    FROM enrollment WHERE studentid = p_studentid AND classid = p_classid;
    IF v_check > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Loi: Sinh vien ' || p_studentid ||
                             ' da dang ky lop ' || p_classid || ' roi!');
        RETURN;
    END IF;
 
    -- 5. Kiem tra SV chua qua 3 lop
    SELECT COUNT(*) INTO v_so_lop_sv
    FROM enrollment WHERE studentid = p_studentid;
    IF v_so_lop_sv >= 3 THEN
        DBMS_OUTPUT.PUT_LINE('Loi: Sinh vien ' || p_studentid ||
                             ' da dang ky du 3 lop! Khong the dang ky them.');
        RETURN;
    END IF;
 
    -- 6. Thuc hien dang ky
    INSERT INTO enrollment (studentid, classid, enrolldate,
                            createdby, createddate, modifiedby, modifieddate)
    VALUES (p_studentid, p_classid, SYSDATE,
            USER, SYSDATE, USER, SYSDATE);
    COMMIT;
 
    DBMS_OUTPUT.PUT_LINE('Thanh cong: SV ' || p_studentid ||
                         ' da dang ky vao lop ' || p_classid ||
                         '. Con lai: ' || (v_capacity - v_so_da_dk - 1) || ' cho.');
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        DBMS_OUTPUT.PUT_LINE('Loi he thong: ' || SQLERRM);
END enroll_student;
/
 
SHOW ERRORS;
 
-- Test enroll_student:
SET SERVEROUTPUT ON;
-- Truong hop thanh cong: SV 107 dang ky lop 3 (chua dang ky, con cho)
BEGIN enroll_student(107, 3); END;
/
-- Truong hop loi: SV khong ton tai
BEGIN enroll_student(999, 1); END;
/
-- Truong hop loi: SV 101 da co 3 lop
BEGIN enroll_student(101, 10); END;
/
-- Truong hop loi: da dang ky roi
BEGIN enroll_student(101, 1); END;
/
 
-- 2.2. update_final_grade(p_studentid, p_classid, p_grade)

CREATE OR REPLACE PROCEDURE update_final_grade (
    p_studentid IN enrollment.studentid%TYPE,
    p_classid   IN enrollment.classid%TYPE,
    p_grade     IN NUMBER
)
IS
    v_check    NUMBER;
    v_grade_cu NUMBER;
BEGIN
    -- 1. Kiem tra diem hop le
    IF p_grade < 0 OR p_grade > 100 THEN
        DBMS_OUTPUT.PUT_LINE('Loi: Diem phai trong khoang 0-100! Diem nhap: ' || p_grade);
        RETURN;
    END IF;
 
    -- 2. Kiem tra ton tai dang ky
    SELECT COUNT(*) INTO v_check
    FROM enrollment WHERE studentid = p_studentid AND classid = p_classid;
    IF v_check = 0 THEN
        DBMS_OUTPUT.PUT_LINE('Loi: Khong tim thay dang ky (SV=' ||
                             p_studentid || ', Lop=' || p_classid || ')!');
        RETURN;
    END IF;
 
    -- 3. Luu diem cu
    SELECT NVL(finalgrade, -1) INTO v_grade_cu
    FROM enrollment WHERE studentid = p_studentid AND classid = p_classid;
 
    -- 4. Cap nhat diem trong ENROLLMENT
    UPDATE enrollment
    SET finalgrade   = p_grade,
        modifiedby   = USER,
        modifieddate = SYSDATE
    WHERE studentid = p_studentid AND classid = p_classid;
 
    -- 5. Dong bo sang bang GRADE bang MERGE INTO
    MERGE INTO grade g
    USING (SELECT p_studentid AS sid, p_classid AS cid, p_grade AS gr FROM DUAL) src
    ON (g.studentid = src.sid AND g.classid = src.cid)
    WHEN MATCHED THEN
        UPDATE SET
            g.grade        = src.gr,
            g.modifiedby   = USER,
            g.modifieddate = SYSDATE
    WHEN NOT MATCHED THEN
        INSERT (studentid, classid, grade, createdby, createddate, modifiedby, modifieddate)
        VALUES (src.sid, src.cid, src.gr, USER, SYSDATE, USER, SYSDATE);
 
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Thanh cong: SV ' || p_studentid ||
                         ' lop ' || p_classid ||
                         ' | Diem cu: ' || CASE WHEN v_grade_cu = -1 THEN 'Chua co'
                                               ELSE TO_CHAR(v_grade_cu) END ||
                         ' -> Diem moi: ' || p_grade);
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        DBMS_OUTPUT.PUT_LINE('Loi he thong: ' || SQLERRM);
END update_final_grade;
/
 
SHOW ERRORS;
 
-- Test update_final_grade:
SET SERVEROUTPUT ON;
-- Truong hop thanh cong:
BEGIN update_final_grade(101, 1, 92); END;
/
-- Truong hop loi: diem ngoai khoang
BEGIN update_final_grade(101, 1, 110); END;
/
-- Truong hop loi: dang ky khong ton tai
BEGIN update_final_grade(999, 1, 80); END;
/
 
-- 2.3. transfer_student(p_studentid, p_old_classid, p_new_classid)

CREATE OR REPLACE PROCEDURE transfer_student (
    p_studentid    IN enrollment.studentid%TYPE,
    p_old_classid  IN enrollment.classid%TYPE,
    p_new_classid  IN enrollment.classid%TYPE
)
IS
    v_check      NUMBER;
    v_capacity   NUMBER;
    v_so_da_dk   NUMBER;
    v_grade_cu   NUMBER;
BEGIN
    SAVEPOINT sp_start;
 
    -- 1. Kiem tra dang ky cu ton tai
    SELECT COUNT(*) INTO v_check
    FROM enrollment WHERE studentid = p_studentid AND classid = p_old_classid;
    IF v_check = 0 THEN
        DBMS_OUTPUT.PUT_LINE('Loi: SV ' || p_studentid ||
                             ' chua dang ky lop ' || p_old_classid);
        RETURN;
    END IF;
 
    -- 2. Kiem tra lop moi ton tai
    SELECT COUNT(*) INTO v_check FROM class WHERE classid = p_new_classid;
    IF v_check = 0 THEN
        DBMS_OUTPUT.PUT_LINE('Loi: Lop moi ' || p_new_classid || ' khong ton tai!');
        RETURN;
    END IF;
 
    -- 3. Kiem tra lop moi con cho
    SELECT capacity INTO v_capacity FROM class WHERE classid = p_new_classid;
    SELECT COUNT(*) INTO v_so_da_dk FROM enrollment WHERE classid = p_new_classid;
    IF v_so_da_dk >= v_capacity THEN
        DBMS_OUTPUT.PUT_LINE('Loi: Lop moi ' || p_new_classid || ' da het cho!');
        RETURN;
    END IF;
 
    -- 4. Kiem tra SV chua dang ky lop moi
    SELECT COUNT(*) INTO v_check
    FROM enrollment WHERE studentid = p_studentid AND classid = p_new_classid;
    IF v_check > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Loi: SV ' || p_studentid ||
                             ' da dang ky lop moi ' || p_new_classid || ' roi!');
        RETURN;
    END IF;
 
    -- 5. Luu diem cu (neu co)
    SELECT NVL(finalgrade, NULL) INTO v_grade_cu
    FROM enrollment WHERE studentid = p_studentid AND classid = p_old_classid;
 
    -- 6. Xoa dang ky cu
    SAVEPOINT sp_xoa_cu;
    DELETE FROM enrollment WHERE studentid = p_studentid AND classid = p_old_classid;
    DBMS_OUTPUT.PUT_LINE('Buoc 1: Da xoa dang ky lop cu ' || p_old_classid);
 
    -- 7. Them dang ky moi
    SAVEPOINT sp_them_moi;
    INSERT INTO enrollment (studentid, classid, enrolldate,
                            finalgrade, createdby, createddate,
                            modifiedby, modifieddate)
    VALUES (p_studentid, p_new_classid, SYSDATE,
            v_grade_cu, USER, SYSDATE, USER, SYSDATE);
    DBMS_OUTPUT.PUT_LINE('Buoc 2: Da them dang ky lop moi ' || p_new_classid);
 
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Thanh cong: SV ' || p_studentid ||
                         ' da chuyen tu lop ' || p_old_classid ||
                         ' sang lop ' || p_new_classid);
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK TO sp_start;
        DBMS_OUTPUT.PUT_LINE('Loi: ' || SQLERRM || ' - Da rollback toan bo!');
END transfer_student;
/
 
SHOW ERRORS;
 
-- Test transfer_student:
SET SERVEROUTPUT ON;
-- Truong hop thanh cong: chuyen SV 107 tu lop 3 sang lop 4
BEGIN transfer_student(107, 3, 4); END;
/
-- Truong hop loi: dang ky cu khong ton tai
BEGIN transfer_student(107, 99, 4); END;
/

-- 2.4. report_class_detail(p_classid)

CREATE OR REPLACE PROCEDURE report_class_detail (
    p_classid IN class.classid%TYPE
)
IS
    v_check      NUMBER;
    v_course     VARCHAR2(50);
    v_giaovien   VARCHAR2(55);
    v_capacity   NUMBER;
    v_so_sv      NUMBER;
    v_diem_tb    NUMBER;
    v_stt        NUMBER := 0;
    v_grade_chu  VARCHAR2(2);
BEGIN
    -- Kiem tra lop ton tai
    SELECT COUNT(*) INTO v_check FROM class WHERE classid = p_classid;
    IF v_check = 0 THEN
        DBMS_OUTPUT.PUT_LINE('Loi: Lop ' || p_classid || ' khong ton tai!');
        RETURN;
    END IF;
 
    -- Lay thong tin lop
    SELECT co.description,
           i.firstname || ' ' || i.lastname,
           cl.capacity
    INTO v_course, v_giaovien, v_capacity
    FROM class cl
    JOIN course     co ON cl.courseno     = co.courseno
    JOIN instructor i  ON cl.instructorid = i.instructorid
    WHERE cl.classid = p_classid;
 
    SELECT COUNT(*), ROUND(AVG(finalgrade), 2)
    INTO v_so_sv, v_diem_tb
    FROM enrollment WHERE classid = p_classid;
 
    -- In header
    DBMS_OUTPUT.PUT_LINE(RPAD('=', 55, '='));
    DBMS_OUTPUT.PUT_LINE('BAO CAO CHI TIET LOP HOC - Ma lop: ' || p_classid);
    DBMS_OUTPUT.PUT_LINE(RPAD('=', 55, '='));
    DBMS_OUTPUT.PUT_LINE('Mon hoc   : ' || v_course);
    DBMS_OUTPUT.PUT_LINE('Giao vien : ' || v_giaovien);
    DBMS_OUTPUT.PUT_LINE('Si so     : ' || v_so_sv || '/' || v_capacity);
    DBMS_OUTPUT.PUT_LINE('Diem TB   : ' || NVL(TO_CHAR(v_diem_tb), 'Chua co diem'));
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 55, '-'));
    DBMS_OUTPUT.PUT_LINE(
        LPAD('STT', 4) || ' | ' ||
        RPAD('Ho Ten Sinh Vien', 22) || ' | ' ||
        LPAD('Diem', 6) || ' | ' ||
        'Xep Loai'
    );
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 55, '-'));
 
    -- Duyet danh sach sinh vien bang cursor FOR LOOP
    FOR rec IN (
        SELECT s.studentid,
               s.firstname || ' ' || s.lastname AS ho_ten,
               e.finalgrade
        FROM enrollment e
        JOIN student s ON e.studentid = s.studentid
        WHERE e.classid = p_classid
        ORDER BY s.lastname, s.firstname
    ) LOOP
        v_stt := v_stt + 1;
 
        -- Xep loai diem chu
        IF rec.finalgrade IS NULL THEN
            v_grade_chu := '--';
        ELSIF rec.finalgrade >= 90 THEN v_grade_chu := 'A';
        ELSIF rec.finalgrade >= 80 THEN v_grade_chu := 'B';
        ELSIF rec.finalgrade >= 70 THEN v_grade_chu := 'C';
        ELSIF rec.finalgrade >= 50 THEN v_grade_chu := 'D';
        ELSE v_grade_chu := 'F';
        END IF;
 
        DBMS_OUTPUT.PUT_LINE(
            LPAD(v_stt, 4) || ' | ' ||
            RPAD(SUBSTR(rec.ho_ten, 1, 22), 22) || ' | ' ||
            LPAD(NVL(TO_CHAR(rec.finalgrade), '--'), 6) || ' | ' ||
            v_grade_chu
        );
    END LOOP;
 
    DBMS_OUTPUT.PUT_LINE(RPAD('=', 55, '='));
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Loi: ' || SQLERRM);
END report_class_detail;
/
 
SHOW ERRORS;
 
-- Test report_class_detail:
SET SERVEROUTPUT ON;
BEGIN report_class_detail(1); END;
/
BEGIN report_class_detail(999); END;
/
 
-- 2.5. sync_grade_from_enrollment()

CREATE OR REPLACE PROCEDURE sync_grade_from_enrollment
IS
    v_insert_count NUMBER := 0;
    v_update_count NUMBER := 0;
    v_check        NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Bat dau dong bo diem tu ENROLLMENT sang GRADE...');
 
    FOR rec IN (
        SELECT studentid, classid, finalgrade
        FROM enrollment
        WHERE finalgrade IS NOT NULL
    ) LOOP
        -- Kiem tra ton tai trong GRADE
        SELECT COUNT(*) INTO v_check
        FROM grade WHERE studentid = rec.studentid AND classid = rec.classid;
 
        IF v_check > 0 THEN
            UPDATE grade
            SET grade        = rec.finalgrade,
                modifiedby   = USER,
                modifieddate = SYSDATE
            WHERE studentid = rec.studentid AND classid = rec.classid;
            v_update_count := v_update_count + 1;
        ELSE
            INSERT INTO grade (studentid, classid, grade,
                               createdby, createddate, modifiedby, modifieddate)
            VALUES (rec.studentid, rec.classid, rec.finalgrade,
                    USER, SYSDATE, USER, SYSDATE);
            v_insert_count := v_insert_count + 1;
        END IF;
    END LOOP;
 
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Dong bo hoan tat!');
    DBMS_OUTPUT.PUT_LINE('  - So ban ghi INSERT moi : ' || v_insert_count);
    DBMS_OUTPUT.PUT_LINE('  - So ban ghi UPDATE     : ' || v_update_count);
    DBMS_OUTPUT.PUT_LINE('  - Tong cong             : ' || (v_insert_count + v_update_count));
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        DBMS_OUTPUT.PUT_LINE('Loi: ' || SQLERRM);
END sync_grade_from_enrollment;
/
 
SHOW ERRORS;
 
-- Test sync_grade_from_enrollment:
SET SERVEROUTPUT ON;
BEGIN sync_grade_from_enrollment; END;
/
SELECT * FROM grade ORDER BY studentid, classid;
 
-- PHAN 3: TRIGGER (4 trigger)

-- 3.1. trg_check_capacity

CREATE OR REPLACE TRIGGER trg_check_capacity
    BEFORE INSERT ON enrollment
    FOR EACH ROW
DECLARE
    v_capacity NUMBER;
    v_so_da_dk NUMBER;
BEGIN
    -- Lay suc chua lop
    SELECT capacity INTO v_capacity
    FROM class WHERE classid = :NEW.classid;
 
    -- Dem so sinh vien da dang ky
    SELECT COUNT(*) INTO v_so_da_dk
    FROM enrollment WHERE classid = :NEW.classid;
 
    -- Kiem tra con cho khong
    IF v_so_da_dk >= v_capacity THEN
        RAISE_APPLICATION_ERROR(
            -20010,
            'Lop ' || :NEW.classid || ' da het cho! (' ||
            v_so_da_dk || '/' || v_capacity || ')'
        );
    END IF;
END trg_check_capacity;
/
 
SHOW ERRORS;
 
-- Test trg_check_capacity:
-- Them thu sinh vien vao lop con cho (thanh cong):
INSERT INTO enrollment (studentid, classid, enrolldate,
    createdby, createddate, modifiedby, modifieddate)
VALUES (107, 7, SYSDATE, USER, SYSDATE, USER, SYSDATE);
COMMIT;
 
-- 3.2. trg_grade_audit_log

CREATE OR REPLACE TRIGGER trg_grade_audit_log
    AFTER UPDATE OF finalgrade ON enrollment
    FOR EACH ROW
BEGIN
    -- Chi ghi log khi diem thuc su thay doi
    IF NVL(:OLD.finalgrade, -1) != NVL(:NEW.finalgrade, -1) THEN
        INSERT INTO grade_audit_log (studentid, classid, grade_cu, grade_moi, thoi_gian, nguoi_sua)
        VALUES (:OLD.studentid, :OLD.classid, :OLD.finalgrade, :NEW.finalgrade, SYSDATE, USER);
    END IF;
END trg_grade_audit_log;
/
 
SHOW ERRORS;
 
-- Test trg_grade_audit_log:
UPDATE enrollment SET finalgrade = 95 WHERE studentid = 101 AND classid = 1;
COMMIT;
SELECT * FROM grade_audit_log;
 
-- Update lai diem khac de xem them ban ghi log:
UPDATE enrollment SET finalgrade = 88 WHERE studentid = 101 AND classid = 1;
COMMIT;
SELECT * FROM grade_audit_log;
 
-- 3.3. trg_prevent_course_delete

CREATE OR REPLACE TRIGGER trg_prevent_course_delete
    BEFORE DELETE ON course
    FOR EACH ROW
DECLARE
    v_so_lop NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_so_lop
    FROM class WHERE courseno = :OLD.courseno;
 
    IF v_so_lop > 0 THEN
        RAISE_APPLICATION_ERROR(
            -20020,
            'Khong the xoa mon hoc ' || :OLD.courseno ||
            ' (' || :OLD.description || ')' ||
            ' vi con ' || v_so_lop || ' lop hoc dang ton tai!'
        );
    END IF;
END trg_prevent_course_delete;
/
 
SHOW ERRORS;
 
-- Test trg_prevent_course_delete:
-- Xoa mon co lop (se bao loi ORA-20020):
DELETE FROM course WHERE courseno = 10;
 
-- Xoa mon khong co lop (thanh cong):
INSERT INTO course VALUES (99, 'Mon Thu Nghiem', 100000, NULL,
    USER, SYSDATE, USER, SYSDATE);
DELETE FROM course WHERE courseno = 99;
-- => 1 row deleted
ROLLBACK;
 
 -- 3.4. trg_update_grade_summary

CREATE OR REPLACE TRIGGER trg_update_grade_summary
    AFTER INSERT OR UPDATE OR DELETE ON enrollment
    FOR EACH ROW
DECLARE
    v_classid      NUMBER;
    v_so_sv        NUMBER;
    v_diem_tb      NUMBER;
    v_max_d        NUMBER;
    v_min_d        NUMBER;
BEGIN
    -- Xac dinh classid theo loai su kien
    IF INSERTING OR UPDATING THEN
        v_classid := :NEW.classid;
    ELSE
        v_classid := :OLD.classid;
    END IF;
 
    -- Tinh lai thong ke cho lop bi anh huong
    SELECT COUNT(finalgrade),
           ROUND(AVG(finalgrade), 2),
           MAX(finalgrade),
           MIN(finalgrade)
    INTO v_so_sv, v_diem_tb, v_max_d, v_min_d
    FROM enrollment
    WHERE classid = v_classid AND finalgrade IS NOT NULL;
 
    -- MERGE INTO: cap nhat hoac them moi vao class_grade_summary
    MERGE INTO class_grade_summary cgs
    USING (SELECT v_classid AS cid FROM DUAL) src
    ON (cgs.classid = src.cid)
    WHEN MATCHED THEN
        UPDATE SET
            so_sv          = v_so_sv,
            diem_tb        = v_diem_tb,
            diem_cao_nhat  = v_max_d,
            diem_thap_nhat = v_min_d,
            cap_nhat_luc   = SYSDATE
    WHEN NOT MATCHED THEN
        INSERT (classid, so_sv, diem_tb, diem_cao_nhat, diem_thap_nhat, cap_nhat_luc)
        VALUES (v_classid, v_so_sv, v_diem_tb, v_max_d, v_min_d, SYSDATE);
END trg_update_grade_summary;
/
 
SHOW ERRORS;
 
-- Test trg_update_grade_summary:
UPDATE enrollment SET finalgrade = 90 WHERE studentid = 103 AND classid = 2;
COMMIT;
SELECT * FROM class_grade_summary WHERE classid = 2;
 
-- PHAN 4: BAO CAO TONG HOP
 
-- 4.1. vw_instructor_workload

CREATE OR REPLACE VIEW vw_instructor_workload AS
SELECT
    i.instructorid,
    i.firstname || ' ' || i.lastname          AS ho_ten,
    COUNT(DISTINCT cl.classid)                AS so_lop,
    COUNT(e.studentid)                        AS tong_sv,
    ROUND(AVG(e.finalgrade), 2)               AS diem_tb_chung,
    CASE
        WHEN COUNT(DISTINCT cl.classid) >= 3 THEN 'Ban nhieu'
        WHEN COUNT(DISTINCT cl.classid) = 2 THEN  'Binh thuong'
        ELSE                                       'Nhe nhang'
    END AS muc_ban
FROM instructor i
LEFT JOIN class      cl ON i.instructorid = cl.instructorid
LEFT JOIN enrollment e  ON cl.classid     = e.classid
GROUP BY i.instructorid, i.firstname, i.lastname
ORDER BY so_lop DESC;
 
SHOW ERRORS;
 
-- Kiem tra view:
SELECT * FROM vw_instructor_workload;

-- 4.2. print_system_report

CREATE OR REPLACE PROCEDURE print_system_report
IS
    v_so_mon NUMBER;
    v_so_lop NUMBER;
    v_so_sv  NUMBER;
    v_so_gv  NUMBER;
BEGIN
    -- Lay so lieu tong the
    SELECT COUNT(*) INTO v_so_mon FROM course;
    SELECT COUNT(*) INTO v_so_lop FROM class;
    SELECT COUNT(*) INTO v_so_sv  FROM student;
    SELECT COUNT(*) INTO v_so_gv  FROM instructor;
 
    -- In header
    DBMS_OUTPUT.PUT_LINE(RPAD('=', 52, '='));
    DBMS_OUTPUT.PUT_LINE('    BAO CAO TOAN HE THONG QUAN LY KHOA HOC');
    DBMS_OUTPUT.PUT_LINE(RPAD('=', 52, '='));
    DBMS_OUTPUT.PUT_LINE('Tong so mon hoc  : ' || v_so_mon);
    DBMS_OUTPUT.PUT_LINE('Tong so lop hoc  : ' || v_so_lop);
    DBMS_OUTPUT.PUT_LINE('Tong so sinh vien: ' || v_so_sv);
    DBMS_OUTPUT.PUT_LINE('Tong so giao vien: ' || v_so_gv);
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 52, '-'));
 
    -- Phan 1: Thong ke giao vien
    DBMS_OUTPUT.PUT_LINE('THONG KE GIAO VIEN:');
    DBMS_OUTPUT.PUT_LINE(
        RPAD('Ho Ten', 25) || ' | ' ||
        LPAD('Lop', 4)     || ' | ' ||
        LPAD('SV', 4)      || ' | ' ||
        LPAD('DTB', 6)     || ' | Muc do'
    );
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 52, '-'));
 
    FOR rec IN (SELECT * FROM vw_instructor_workload) LOOP
        DBMS_OUTPUT.PUT_LINE(
            RPAD(SUBSTR(rec.ho_ten, 1, 25), 25) || ' | ' ||
            LPAD(rec.so_lop, 4)                 || ' | ' ||
            LPAD(rec.tong_sv, 4)                || ' | ' ||
            LPAD(NVL(TO_CHAR(rec.diem_tb_chung), '--'), 6) || ' | ' ||
            rec.muc_ban
        );
    END LOOP;
 
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 52, '-'));
 
    -- Phan 2: Top 3 mon hoc duoc dang ky nhieu nhat
    DBMS_OUTPUT.PUT_LINE('TOP 3 MON HOC DUOC DANG KY NHIEU NHAT:');
    FOR rec IN (SELECT * FROM vw_top_courses WHERE hang <= 3) LOOP
        DBMS_OUTPUT.PUT_LINE(
            '  ' || rec.hang || '. ' ||
            RPAD(SUBSTR(rec.description, 1, 28), 28) ||
            ' - ' || rec.tong_dk || ' luot dang ky'
        );
    END LOOP;
 
    DBMS_OUTPUT.PUT_LINE(RPAD('=', 52, '='));
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Loi: ' || SQLERRM);
END print_system_report;
/
 
SHOW ERRORS;
 
-- Chay bao cao tong hop:
SET SERVEROUTPUT ON SIZE 1000000;
BEGIN print_system_report; END;
/
 