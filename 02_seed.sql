/* =====================================================================
   Car Rental Database - 02_seed.sql
   Invented (not real) sample data. Run AFTER 01_schema.sql, once.
   Dates are relative to today, so "overdue" and "current" rentals
   stay correct whenever the script is run.
   Edge cases included:
     - an inactive customer (Ilir Rama)
     - a customer with an expired driving license (Hana Kelmendi)
     - a car in maintenance and a retired (inactive) car
     - an overdue rental that was not returned (RentalId 10)
     - late returns with late fees (RentalId 3 and 8)
     - a cancelled rental (RentalId 9)
     - a future booking and a rental with no payment yet (RentalId 12)
   ===================================================================== */

USE CarRentalDB;
GO

DECLARE @Today DATE = CAST(GETDATE() AS DATE);

/* ---------- Lookup tables ---------- */
INSERT INTO dbo.CarCategories (Name, DailyPrice) VALUES
    (N'Economy', 25.00),   -- 1
    (N'Compact', 35.00),   -- 2
    (N'SUV',     60.00),   -- 3
    (N'Luxury', 110.00);   -- 4

INSERT INTO dbo.PaymentMethods (Name) VALUES
    (N'Cash'),             -- 1
    (N'Card'),             -- 2
    (N'Bank Transfer');    -- 3

/* ---------- Branches ---------- */
INSERT INTO dbo.Branches (Name, City, Address, Phone, IsActive) VALUES
    (N'Prishtina Center',  N'Prishtina', N'Bulevardi Nene Tereza 10', N'+383 38 100 100', 1),  -- 1
    (N'Prizren Old Town',  N'Prizren',   N'Rr. Shadervan 5',          N'+383 29 200 200', 1),  -- 2
    (N'Peja Station',      N'Peja',      N'Rr. Mbreteresha Teuta 22', N'+383 39 300 300', 1),  -- 3
    (N'Ferizaj Main',      N'Ferizaj',   N'Rr. Sadik Shala 14',       N'+383 290 400 400', 1); -- 4

/* ---------- Extras ---------- */
INSERT INTO dbo.Extras (Name, PricePerDay) VALUES
    (N'GPS Navigation',   5.00),   -- 1
    (N'Child Seat',       4.00),   -- 2
    (N'Additional Driver', 8.00),  -- 3
    (N'Roof Box',         6.00);   -- 4

/* ---------- Car models ---------- */
INSERT INTO dbo.CarModels (Brand, ModelName, Seats, CategoryId) VALUES
    (N'Volkswagen', N'Polo',     5, 1),   -- 1
    (N'Skoda',      N'Fabia',    5, 1),   -- 2
    (N'Toyota',     N'Yaris',    5, 1),   -- 3
    (N'Volkswagen', N'Golf',     5, 2),   -- 4
    (N'Renault',    N'Megane',   5, 2),   -- 5
    (N'Toyota',     N'RAV4',     5, 3),   -- 6
    (N'Dacia',      N'Duster',   5, 3),   -- 7
    (N'BMW',        N'5 Series', 5, 4),   -- 8
    (N'Mercedes',   N'E-Class',  5, 4),   -- 9
    (N'Hyundai',    N'Tucson',   5, 3);   -- 10

/* ---------- Cars ---------- */
INSERT INTO dbo.Cars (LicensePlate, ModelId, BranchId, ManufactureYear, Mileage, Status, IsActive) VALUES
    (N'01-101-KS',  1, 1, 2022, 45000, N'Available',   1),   -- 1
    (N'01-102-KS',  2, 1, 2021, 61000, N'Available',   1),   -- 2
    (N'01-203-KS',  4, 1, 2023, 18000, N'Available',   1),   -- 3
    (N'20-304-KS',  3, 2, 2022, 39000, N'Available',   1),   -- 4
    (N'20-305-KS',  5, 2, 2020, 82000, N'Available',   1),   -- 5
    (N'30-406-KS',  6, 3, 2023, 15000, N'Available',   1),   -- 6
    (N'30-407-KS',  7, 3, 2021, 57000, N'Available',   1),   -- 7
    (N'01-508-KS',  8, 1, 2024,  9000, N'Available',   1),   -- 8
    (N'01-509-KS',  9, 1, 2023, 21000, N'Available',   1),   -- 9
    (N'70-610-KS', 10, 4, 2022, 43000, N'Available',   1),   -- 10
    (N'70-611-KS',  1, 4, 2019, 98000, N'Maintenance', 1),   -- 11 (in maintenance)
    (N'20-312-KS',  6, 2, 2018,120000, N'Available',   0);   -- 12 (retired)

/* ---------- Customers ---------- */
INSERT INTO dbo.Customers (FullName, Email, Phone, DrivingLicenseNo, LicenseExpiry, IsActive) VALUES
    (N'Arben Krasniqi',   N'arben.krasniqi@example.com',   N'+383 44 111 001', N'KS-DL-100001', DATEADD(YEAR, 3, @Today), 1),  -- 1
    (N'Drita Gashi',      N'drita.gashi@example.com',      N'+383 44 111 002', N'KS-DL-100002', DATEADD(YEAR, 4, @Today), 1),  -- 2
    (N'Blerim Hoxha',     N'blerim.hoxha@example.com',     N'+383 44 111 003', N'KS-DL-100003', DATEADD(YEAR, 2, @Today), 1),  -- 3
    (N'Elira Berisha',    N'elira.berisha@example.com',    N'+383 44 111 004', N'KS-DL-100004', DATEADD(YEAR, 5, @Today), 1),  -- 4
    (N'Fatos Morina',     N'fatos.morina@example.com',     N'+383 44 111 005', N'KS-DL-100005', DATEADD(YEAR, 1, @Today), 1),  -- 5
    (N'Gentiana Shala',   N'gentiana.shala@example.com',   N'+383 44 111 006', N'KS-DL-100006', DATEADD(YEAR, 3, @Today), 1),  -- 6
    (N'Hana Kelmendi',    N'hana.kelmendi@example.com',    N'+383 44 111 007', N'KS-DL-100007', DATEADD(DAY, -30, @Today), 1), -- 7 (expired license)
    (N'Ilir Rama',        N'ilir.rama@example.com',        N'+383 44 111 008', N'KS-DL-100008', DATEADD(YEAR, 2, @Today), 0),  -- 8 (inactive)
    (N'Jeta Bytyqi',      N'jeta.bytyqi@example.com',      N'+383 44 111 009', N'KS-DL-100009', DATEADD(YEAR, 4, @Today), 1),  -- 9
    (N'Kushtrim Ahmeti',  N'kushtrim.ahmeti@example.com',  N'+383 44 111 010', N'KS-DL-100010', DATEADD(YEAR, 2, @Today), 1);  -- 10

/* ---------- Rentals ----------
   TotalPrice = days * DailyPrice + extras (late fee is stored separately).
   LateFee    = late days * DailyPrice * 1.5                              */
INSERT INTO dbo.Rentals (CustomerId, CarId, StartDate, EndDate, ReturnDate, DailyPrice, TotalPrice, LateFee, Status) VALUES
    ( 1,  1, DATEADD(DAY,-90,@Today), DATEADD(DAY,-85,@Today), DATEADD(DAY,-85,@Today),  25.00, 125.00,   0.00, N'Returned'),  -- 1
    ( 2,  3, DATEADD(DAY,-80,@Today), DATEADD(DAY,-75,@Today), DATEADD(DAY,-75,@Today),  35.00, 175.00,   0.00, N'Returned'),  -- 2
    ( 3,  6, DATEADD(DAY,-70,@Today), DATEADD(DAY,-63,@Today), DATEADD(DAY,-61,@Today),  60.00, 455.00, 180.00, N'Returned'),  -- 3 (2 days late, GPS)
    ( 4,  8, DATEADD(DAY,-60,@Today), DATEADD(DAY,-57,@Today), DATEADD(DAY,-57,@Today), 110.00, 345.00,   0.00, N'Returned'),  -- 4 (GPS)
    ( 5,  4, DATEADD(DAY,-50,@Today), DATEADD(DAY,-45,@Today), DATEADD(DAY,-45,@Today),  25.00, 145.00,   0.00, N'Returned'),  -- 5 (child seat)
    ( 1,  9, DATEADD(DAY,-40,@Today), DATEADD(DAY,-36,@Today), DATEADD(DAY,-36,@Today), 110.00, 440.00,   0.00, N'Returned'),  -- 6
    ( 6,  5, DATEADD(DAY,-30,@Today), DATEADD(DAY,-25,@Today), DATEADD(DAY,-25,@Today),  35.00, 195.00,   0.00, N'Returned'),  -- 7 (child seat)
    ( 9,  7, DATEADD(DAY,-20,@Today), DATEADD(DAY,-15,@Today), DATEADD(DAY,-13,@Today),  60.00, 340.00, 180.00, N'Returned'),  -- 8 (2 days late, extra driver)
    ( 2,  2, DATEADD(DAY,-12,@Today), DATEADD(DAY, -9,@Today), NULL,                     25.00,  75.00,   0.00, N'Cancelled'), -- 9
    (10, 10, DATEADD(DAY,-10,@Today), DATEADD(DAY, -3,@Today), NULL,                     60.00, 420.00,   0.00, N'Active'),    -- 10 (OVERDUE, not returned)
    ( 3,  1, DATEADD(DAY, -2,@Today), DATEADD(DAY,  3,@Today), NULL,                     25.00, 150.00,   0.00, N'Active'),    -- 11 (current, GPS)
    ( 4,  3, DATEADD(DAY,  5,@Today), DATEADD(DAY,  9,@Today), NULL,                     35.00, 140.00,   0.00, N'Active');    -- 12 (future booking, unpaid)

/* ---------- Rental extras (many-to-many) ---------- */
INSERT INTO dbo.RentalExtras (RentalId, ExtraId, Quantity) VALUES
    ( 3, 1, 1),   -- GPS on rental 3
    ( 4, 1, 1),   -- GPS on rental 4
    ( 5, 2, 1),   -- child seat on rental 5
    ( 7, 2, 1),   -- child seat on rental 7
    ( 8, 3, 1),   -- additional driver on rental 8
    (11, 1, 1);   -- GPS on rental 11

/* ---------- Payments ---------- */
INSERT INTO dbo.Payments (RentalId, MethodId, Amount, PaidAt) VALUES
    ( 1, 2, 125.00, CAST(DATEADD(DAY,-90,@Today) AS DATETIME2)),
    ( 2, 1, 175.00, CAST(DATEADD(DAY,-80,@Today) AS DATETIME2)),
    ( 3, 2, 455.00, CAST(DATEADD(DAY,-70,@Today) AS DATETIME2)),
    ( 3, 1, 180.00, CAST(DATEADD(DAY,-61,@Today) AS DATETIME2)),   -- late fee paid in cash
    ( 4, 2, 345.00, CAST(DATEADD(DAY,-60,@Today) AS DATETIME2)),
    ( 5, 1, 145.00, CAST(DATEADD(DAY,-50,@Today) AS DATETIME2)),
    ( 6, 3, 440.00, CAST(DATEADD(DAY,-40,@Today) AS DATETIME2)),
    ( 7, 2, 195.00, CAST(DATEADD(DAY,-30,@Today) AS DATETIME2)),
    ( 8, 2, 340.00, CAST(DATEADD(DAY,-20,@Today) AS DATETIME2)),
    ( 8, 1, 180.00, CAST(DATEADD(DAY,-13,@Today) AS DATETIME2)),   -- late fee paid in cash
    (10, 1, 200.00, CAST(DATEADD(DAY,-10,@Today) AS DATETIME2)),   -- partial payment (deposit)
    (11, 2, 150.00, CAST(DATEADD(DAY, -2,@Today) AS DATETIME2));
GO

PRINT N'02_seed.sql finished: sample data inserted.';
GO
