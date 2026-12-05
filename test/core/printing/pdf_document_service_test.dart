import 'dart:convert';

import 'package:classkhata/core/money/money.dart';
import 'package:classkhata/core/printing/pdf_document_service.dart';
import 'package:classkhata/features/fees/domain/entities/fee_entities.dart';
import 'package:classkhata/features/inventory/domain/entities/inventory_entities.dart';
import 'package:classkhata/features/payroll/domain/entities/payroll_entities.dart';
import 'package:classkhata/features/payroll/domain/entities/staff_profile.dart';
import 'package:classkhata/features/students/domain/entities/student_entities.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

void main() {
  group('PdfDocumentService Tests', () {
    test('generateFeeReceiptPdf produces valid PDF bytes for roll80 and A4', () async {
      final receipt = Receipt(
        id: 1,
        receiptNumber: 'RCP-000001',
        voucherId: 10,
        studentId: 101,
        amount: Money.fromRupees(5000),
        qrData: jsonEncode({'receipt': 'RCP-000001', 'amount': 5000}),
        receiptDate: DateTime(2026, 10, 15),
        isCancelled: false,
      );

      // 1. Thermal Roll 80mm
      final thermalBytes = await PdfDocumentService.generateFeeReceiptPdf(
        receipt: receipt,
        studentName: 'Muhammad Ali',
        voucherNumber: 'VCH-2026-10-001',
        rollNumber: 'R-101',
        batchName: 'Grade 9 - Morning',
        academyName: 'Al-Hadi Grammar School',
        academyAddress: 'Gulshan-e-Iqbal, Karachi',
        academyPhone: '021-34567890',
      );

      expect(thermalBytes, isNotEmpty);
      // Validate PDF magic number %PDF-
      expect(String.fromCharCodes(thermalBytes.take(5)), equals('%PDF-'));

      // 2. Standard A4
      final a4Bytes = await PdfDocumentService.generateFeeReceiptPdf(
        receipt: receipt,
        studentName: 'Muhammad Ali',
        voucherNumber: 'VCH-2026-10-001',
        rollNumber: 'R-101',
        batchName: 'Grade 9 - Morning',
        academyName: 'Al-Hadi Grammar School',
        academyAddress: 'Gulshan-e-Iqbal, Karachi',
        academyPhone: '021-34567890',
        format: PdfPageFormat.a4,
      );

      expect(a4Bytes, isNotEmpty);
      expect(String.fromCharCodes(a4Bytes.take(5)), equals('%PDF-'));
    });

    test('generateFeeVoucherPdf produces valid 2-copy voucher PDF', () async {
      final voucher = FeeVoucher(
        id: 1,
        voucherNumber: 'VCH-2026-10-001',
        studentId: 101,
        batchId: 5,
        monthYear: '2026-10',
        issueDate: DateTime(2026, 10),
        dueDate: DateTime(2026, 10, 10),
        baseAmount: Money.fromRupees(6500),
        discount: Money.fromRupees(500),
        lateFee: Money.fromRupees(300),
        carryForward: Money.fromRupees(1000),
        totalDue: Money.fromRupees(7000),
        amountPaid: const Money.zero(),
        status: VoucherStatus.unpaid,
        createdAt: DateTime(2026, 10),
      );

      final voucherBytes = await PdfDocumentService.generateFeeVoucherPdf(
        voucher: voucher,
        studentName: 'Fatima Zahra',
        rollNumber: 'R-102',
        batchName: 'Grade 10 - Biology',
        academyName: 'The Educators Campus',
        academyAddress: 'Main Boulevard, Lahore',
        academyPhone: '042-35789012',
      );

      expect(voucherBytes, isNotEmpty);
      expect(String.fromCharCodes(voucherBytes.take(5)), equals('%PDF-'));
    });

    test('generatePayslipPdf produces valid staff payslip PDF', () async {
      final run = PayrollRun(
        id: 1,
        monthYear: '2026-10',
        staffId: 5,
        staffName: 'Sir Tariq Mahmood',
        designation: 'Senior Physics Teacher',
        baseSalary: Money.fromRupees(60000),
        allowances: Money.fromRupees(10000),
        deductions: Money.fromRupees(2500),
        advanceRecovery: Money.fromRupees(5000),
        netSalary: Money.fromRupees(62500),
        status: 'paid',
        paidAt: DateTime(2026, 10, 5),
        paymentMode: 'bank',
      );

      final payslipBytes = await PdfDocumentService.generatePayslipPdf(
        run: run,
        academyName: 'Beaconhouse School System',
        academyAddress: 'F-8/3, Islamabad',
        academyPhone: '051-2856789',
      );

      expect(payslipBytes, isNotEmpty);
      expect(String.fromCharCodes(payslipBytes.take(5)), equals('%PDF-'));
    });

    test('generateStudentIdCardPdf and fee ledger produce valid PDF', () async {
      final student = Student(
        id: 101,
        rollNumber: 'STD-2026-001',
        batchId: 1,
        name: 'Ahmed Raza',
        guardianPhone: '03001234567',
        joiningDate: DateTime(2026, 1, 15),
        status: StudentStatus.active,
      );

      final idCardBytes = await PdfDocumentService.generateStudentIdCardPdf(
        student: student,
        academyName: 'City School',
        batchName: 'Class 8-A',
      );

      expect(idCardBytes, isNotEmpty);
      expect(String.fromCharCodes(idCardBytes.take(5)), equals('%PDF-'));

      final history = [
        FeeVoucher(
          id: 1,
          voucherNumber: 'VOU-202601-0001',
          studentId: 101,
          batchId: 1,
          monthYear: '2026-01',
          issueDate: DateTime(2026, 1),
          dueDate: DateTime(2026, 1, 10),
          baseAmount: Money.fromRupees(5000),
          discount: const Money.zero(),
          lateFee: const Money.zero(),
          carryForward: const Money.zero(),
          totalDue: Money.fromRupees(5000),
          amountPaid: Money.fromRupees(5000),
          status: VoucherStatus.paid,
          createdAt: DateTime(2026, 1),
        ),
        FeeVoucher(
          id: 2,
          voucherNumber: 'VOU-202602-0001',
          studentId: 101,
          batchId: 1,
          monthYear: '2026-02',
          issueDate: DateTime(2026, 2),
          dueDate: DateTime(2026, 2, 10),
          baseAmount: Money.fromRupees(5000),
          discount: const Money.zero(),
          lateFee: const Money.zero(),
          carryForward: const Money.zero(),
          totalDue: Money.fromRupees(5000),
          amountPaid: Money.fromRupees(2000),
          status: VoucherStatus.partial,
          createdAt: DateTime(2026, 2),
        ),
      ];

      final feeCardBytes = await PdfDocumentService.generateStudentFeeCardPdf(
        student: student,
        batchName: 'Class 8-A',
        academyName: 'City School',
        history: history,
      );
      expect(feeCardBytes, isNotEmpty);
      expect(String.fromCharCodes(feeCardBytes.take(5)), equals('%PDF-'));
    });

    test('generateBatchVouchersPdf supports batchNamesById and itemized/cancelled receipts', () async {
      final v1 = FeeVoucher(
        id: 11,
        voucherNumber: 'VOU-202610-0011',
        studentId: 201,
        batchId: 3,
        monthYear: '2026-10',
        issueDate: DateTime(2026, 10),
        dueDate: DateTime(2026, 10, 12),
        baseAmount: Money.fromRupees(4000),
        discount: Money.fromRupees(500),
        lateFee: const Money.zero(),
        carryForward: Money.fromRupees(1000),
        totalDue: Money.fromRupees(4500),
        amountPaid: Money.fromRupees(4500),
        status: VoucherStatus.paid,
        createdAt: DateTime(2026, 10),
      );

      final batchBytes = await PdfDocumentService.generateBatchVouchersPdf(
        vouchers: [v1],
        studentNames: {201: 'Zainab Khan'},
        studentRolls: {201: 'R-201'},
        batchName: 'Fallback Batch',
        batchNamesById: {3: 'Grade 5 - Tulip'},
        academyName: 'Greenfield Academy',
      );
      expect(batchBytes, isNotEmpty);
      expect(String.fromCharCodes(batchBytes.take(5)), equals('%PDF-'));

      final cancelledReceipt = Receipt(
        id: 9,
        receiptNumber: 'RCP-000009',
        voucherId: 11,
        studentId: 201,
        amount: Money.fromRupees(4500),
        qrData: jsonEncode({'receipt': 'RCP-000009'}),
        receiptDate: DateTime(2026, 10, 5),
        isCancelled: true,
      );

      final a4Receipt = await PdfDocumentService.generateFeeReceiptPdf(
        receipt: cancelledReceipt,
        studentName: 'Zainab Khan',
        guardianName: 'Imran Khan',
        voucherNumber: v1.voucherNumber,
        rollNumber: 'R-201',
        batchName: 'Grade 5 - Tulip',
        paymentMode: 'hand_cash',
        academyName: 'Greenfield Academy',
        voucher: v1,
        format: PdfPageFormat.a4,
      );
      expect(a4Receipt, isNotEmpty);
      expect(String.fromCharCodes(a4Receipt.take(5)), equals('%PDF-'));
    });

    test('generateSaleReceiptPdf and generatePurchaseBillPdf render A4 and roll80 PDFs', () async {
      final sale = SaleRecord(
        id: 1,
        saleNumber: 'POS-20261015-001',
        customerName: 'Ali Hassan',
        customerPhone: '03001112223',
        customerType: 'student',
        studentId: 101,
        studentName: 'Ali Hassan',
        totalAmount: Money.fromRupees(1200),
        discountAmount: Money.fromRupees(100),
        netAmount: Money.fromRupees(1100),
        paidAmount: Money.fromRupees(800),
        changeAmount: const Money.zero(),
        paymentMode: 'partial_credit',
        notes: 'Remaining Rs. 300 on Udhar',
        saleDate: DateTime(2026, 10, 15, 11, 30),
      );
      final saleItems = [
        SaleLineItem(
          id: 1,
          saleId: 1,
          itemId: 5,
          itemName: 'Class 9 Chemistry Textbook',
          quantity: 2,
          unitCost: Money.fromRupees(450),
          unitPrice: Money.fromRupees(600),
          totalAmount: Money.fromRupees(1200),
        ),
      ];

      final saleThermal = await PdfDocumentService.generateSaleReceiptPdf(
        sale: sale,
        items: saleItems,
        academyName: 'Greenfield School Store',
        academyPhone: '042-1234567',
        academyAddress: 'Model Town, Lahore',
        format: PdfPageFormat.roll80,
      );
      final saleA4 = await PdfDocumentService.generateSaleReceiptPdf(
        sale: sale,
        items: saleItems,
        academyName: 'Greenfield School Store',
        format: PdfPageFormat.a4,
      );
      expect(String.fromCharCodes(saleThermal.take(5)), equals('%PDF-'));
      expect(String.fromCharCodes(saleA4.take(5)), equals('%PDF-'));

      final purchase = PurchaseRecord(
        id: 2,
        purchaseNumber: 'PUR-20261015-002',
        supplierId: 7,
        supplierName: 'Urdu Bazar Book Traders',
        totalAmount: Money.fromRupees(25000),
        paidAmount: Money.fromRupees(15000),
        paymentMode: 'bank',
        invoiceNumber: 'INV-9981',
        notes: 'Balance payable in 15 days',
        purchaseDate: DateTime(2026, 10, 15, 14, 0),
      );
      final purchaseItems = [
        PurchaseLineItem(
          id: 1,
          purchaseId: 2,
          itemId: 5,
          itemName: 'Class 9 Chemistry Textbook',
          quantity: 50,
          unitCost: Money.fromRupees(500),
          totalCost: Money.fromRupees(25000),
        ),
      ];

      final purA4 = await PdfDocumentService.generatePurchaseBillPdf(
        purchase: purchase,
        items: purchaseItems,
        academyName: 'Greenfield School Store',
      );
      final purThermal = await PdfDocumentService.generatePurchaseBillPdf(
        purchase: purchase,
        items: purchaseItems,
        academyName: 'Greenfield School Store',
        format: PdfPageFormat.roll80,
      );
      expect(String.fromCharCodes(purA4.take(5)), equals('%PDF-'));
      expect(String.fromCharCodes(purThermal.take(5)), equals('%PDF-'));
    });

    test('generateStaffJoiningDossierPdf paginates long terms without overflowing', () async {
      final staff = StaffMember(
        id: 1,
        staffCode: 'STF-0001',
        name: 'Ayesha Siddiqui',
        phone: '03219876543',
        designation: 'Senior Mathematics Teacher',
        cnic: '35202-1234567-2',
        joiningDate: DateTime(2026, 8, 1),
        status: StaffStatus.active,
      );
      const profile = StaffProfile(
        highestQualification: 'M.Phil Mathematics',
        basicSalary: 55000,
        allowances: 5000,
      );
      final longTerms = List.generate(
        60,
        (i) => 'Clause ${i + 1}: Faculty members must submit weekly lesson plans and follow campus examination policies.',
      ).join('\n');

      final dossierBytes = await PdfDocumentService.generateStaffJoiningDossierPdf(
        staff: staff,
        profile: profile,
        academyName: 'Greenfield Grammar School',
        schoolTerms: longTerms,
      );
      expect(dossierBytes, isNotEmpty);
      expect(String.fromCharCodes(dossierBytes.take(5)), equals('%PDF-'));
    });
  });
}
