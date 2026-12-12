import React, { useState } from 'react';
import { DataStoreProvider, useDataStore } from './services/dataStore';
import { ROLE_PERMISSION_MATRIX } from './types/models';
import { HomeShell } from './components/HomeShell';
import { ToastBanner } from './components/CommonUi';
import { LoginScreen } from './screens/LoginScreen';
import { OutletPortalScreen } from './screens/OutletPortalScreen';
import { DashboardScreen } from './screens/DashboardScreen';
import { NewOrderScreen } from './screens/NewOrderScreen';
import { MobilePosScreen } from './screens/MobilePosScreen';
import { OrdersScreen } from './screens/OrdersScreen';
import { BillsScreen } from './screens/BillsScreen';
import { SaleDocumentsScreen } from './screens/SaleDocumentsScreen';
import { PaymentVouchersScreen } from './screens/PaymentVouchersScreen';
import {
  BranchTransfersScreen,
  ProductionScreen,
  ProductsScreen,
  RawMaterialsScreen,
  StockLedgerScreen,
} from './screens/InventoryMfgScreens';
import {
  PartyLedgerScreen,
  PurchaseOrdersScreen,
  PurchasesScreen,
  QuotationsReturnsScreen,
  RoutesCommissionsScreen,
} from './screens/PurchasePartyScreens';
import {
  AnalyticsBackupScreen,
  CashBankScreen,
  GstReportsScreen,
  IncomeExpenseScreen,
  StaffPayrollScreen,
} from './screens/AccountingScreens';
import {
  BinScreen,
  BulkWhatsAppScreen,
  CustomersScreen,
  ErpPlanScreen,
  GovernanceSecurityScreen,
  MessageHistoryScreen,
  SettingsScreen,
  TemplatesScreen,
} from './screens/CrmSystemScreens';

const WorkspaceRouter: React.FC = () => {
  const {
    user,
    authReady,
    isDemoMode,
    myRoleDoc,
    effectiveRole,
    activeEmail,
    toast,
    signOut,
  } = useDataStore();

  const [activeTab, setActiveTab] = useState('home');

  if (!authReady) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-[#F4F7F6] text-xs font-semibold text-slate-600">
        Loading OrderDesk Workspace...
      </div>
    );
  }

  if (!user && !isDemoMode) {
    return (
      <>
        <LoginScreen />
        <ToastBanner toast={toast} />
      </>
    );
  }

  if (myRoleDoc && !myRoleDoc.active) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-[#F4F7F6] p-4">
        <div className="max-w-md rounded-xl border border-rose-200 bg-white p-6 text-center shadow-sm">
          <h2 className="text-base font-bold text-rose-700">Account Disabled</h2>
          <p className="mt-2 text-xs text-slate-600">
            Access for <strong>{activeEmail}</strong> is currently disabled by the owner.
          </p>
          <button
            type="button"
            onClick={signOut}
            className="mt-4 rounded-lg bg-slate-900 px-4 py-2 text-xs font-bold text-white"
          >
            Sign Out
          </button>
        </div>
        <ToastBanner toast={toast} />
      </div>
    );
  }

  if (ROLE_PERMISSION_MATRIX.isOutletPartner(effectiveRole)) {
    return (
      <>
        <OutletPortalScreen />
        <ToastBanner toast={toast} />
      </>
    );
  }

  const resolvedTab = ROLE_PERMISSION_MATRIX.canAccessTab(effectiveRole, activeTab) ? activeTab : 'home';

  const renderTab = () => {
    switch (resolvedTab) {
      case 'home':
        return <DashboardScreen onNavigateTab={setActiveTab} />;
      case 'mobile_pos':
        return <MobilePosScreen />;
      case 'new_order':
        return <NewOrderScreen onNavigateTab={setActiveTab} />;
      case 'orders':
        return <OrdersScreen />;
      case 'bills':
        return <BillsScreen />;
      case 'payment_in':
        return <PaymentVouchersScreen voucherType="payment_in" />;
      case 'payment_out':
        return <PaymentVouchersScreen voucherType="payment_out" />;
      case 'proforma_invoice':
        return <SaleDocumentsScreen docType="proforma" />;
      case 'sale_order':
        return <SaleDocumentsScreen docType="sale_order" />;
      case 'delivery_challan':
        return <SaleDocumentsScreen docType="delivery_challan" />;
      case 'quotations_returns':
        return <QuotationsReturnsScreen initialTab="quotes" />;
      case 'sale_return':
        return <QuotationsReturnsScreen initialTab="credit_notes" />;
      case 'purchase_return':
        return <QuotationsReturnsScreen initialTab="debit_notes" />;
      case 'customer_ledger':
        return <PartyLedgerScreen mode="customer" />;
      case 'supplier_ledger':
        return <PartyLedgerScreen mode="supplier" />;
      case 'routes_commissions':
        return <RoutesCommissionsScreen />;
      case 'purchases':
        return <PurchasesScreen />;
      case 'purchase_order':
        return <PurchaseOrdersScreen />;
      case 'products':
        return <ProductsScreen />;
      case 'raw_materials':
        return <RawMaterialsScreen />;
      case 'production':
        return <ProductionScreen />;
      case 'stock_ledger':
        return <StockLedgerScreen />;
      case 'branch_transfers':
        return <BranchTransfersScreen />;
      case 'income_expense':
        return <IncomeExpenseScreen />;
      case 'cash_bank':
        return <CashBankScreen />;
      case 'staff_payroll':
        return <StaffPayrollScreen />;
      case 'gst_reports':
        return <GstReportsScreen />;
      case 'analytics_backup':
        return <AnalyticsBackupScreen />;
      case 'customers':
        return <CustomersScreen />;
      case 'templates':
        return <TemplatesScreen />;
      case 'bulk_whatsapp':
        return <BulkWhatsAppScreen />;
      case 'message_logs':
        return <MessageHistoryScreen />;
      case 'governance':
        return <GovernanceSecurityScreen />;
      case 'settings':
        return <SettingsScreen />;
      case 'bin':
        return <BinScreen />;
      case 'erp_plan':
        return <ErpPlanScreen onNavigateTab={setActiveTab} />;
      default:
        return <DashboardScreen onNavigateTab={setActiveTab} />;
    }
  };

  return (
    <>
      <HomeShell activeTab={resolvedTab} onSelectTab={setActiveTab}>
        {renderTab()}
      </HomeShell>
      <ToastBanner toast={toast} />
    </>
  );
};

export const App: React.FC = () => (
  <DataStoreProvider>
    <WorkspaceRouter />
  </DataStoreProvider>
);

export default App;
