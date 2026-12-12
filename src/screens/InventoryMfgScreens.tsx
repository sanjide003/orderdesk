import React, { useMemo, useState } from 'react';
import {
  ArrowRight,
  Boxes,
  CheckCircle2,
  Download,
  Factory,
  Package,
  Plus,
  QrCode,
  Send,
  Trash2,
  Truck,
} from 'lucide-react';
import { useDataStore } from '../services/dataStore';
import {
  BomIngredient,
  ProductBomModel,
  ProductModel,
  ProductPack,
  ProductionBatchModel,
  ProductionRequestItem,
  ProductionRequestModel,
  RAW_UNITS,
  RawMaterialModel,
  StockTransferItem,
  StockTransferModel,
  packStockForUnit,
} from '../types/models';
import { buildInventorySummary, previewBatchPlan } from '../services/inventoryService';
import { exportProductsExcel } from '../services/excelService';
import {
  GeneratedPdfResult,
  generateBarcodeLabelsPdf,
  generateStockTransferPdf,
} from '../services/pdfDocumentService';
import { CompactHeader, ConfirmDialog, KpiCard, Modal, PdfPreviewModal, StatusBadge, useActionLock } from '../components/CommonUi';

// ============================================================================
// 1. Products & Catalog Screen (Branch Stock Matrix + Barcode 2x6 / 3x8 PDF)
// ============================================================================
export const ProductsScreen: React.FC = () => {
  const {
    profile,
    products,
    businessUnits,
    saveProduct,
    adjustProductUnitStock,
    softDeleteProduct,
    showToast,
  } = useDataStore();

  const activeProducts = useMemo(() => products.filter((p) => !p.isDeleted), [products]);
  const activeUnits = useMemo(() => businessUnits.filter((u) => !u.isDeleted && u.active), [businessUnits]);

  const [search, setSearch] = useState('');
  const [editProd, setEditProd] = useState<ProductModel | null>(null);
  const [stockModal, setStockModal] = useState<{ prod: ProductModel; pack: ProductPack } | null>(null);
  const [stockUnitId, setStockUnitId] = useState(activeUnits[0]?.id || 'unit_main');
  const [stockQty, setStockQty] = useState('0');
  const [stockReason, setStockReason] = useState('Manual Stock Adjustment');
  const [pdfPreview, setPdfPreview] = useState<GeneratedPdfResult | null>(null);
  const [deleteTarget, setDeleteTarget] = useState<ProductModel | null>(null);
  const [saveConfirmOpen, setSaveConfirmOpen] = useState(false);
  const [adjConfirmOpen, setAdjConfirmOpen] = useState(false);
  const { isBusy, runLocked } = useActionLock();

  const openNewProduct = () => {
    setEditProd({
      id: '',
      name: '',
      origin: 'Lakshadweep',
      active: true,
      isDeleted: false,
      deletedAt: null,
      hsnCode: '2103',
      gstPercent: 5,
      gstInclusive: true,
      packs: [
        {
          label: '250g',
          price: 250,
          wholesalePrice: 210,
          distributorPrice: 190,
          wholesaleMinQty: 10,
          barcode: '',
          taxNote: '',
          deliveryCharge: 0,
          unitCogs: 120,
          finishedStock: 0,
          branchStocks: { unit_main: 0 },
        },
      ],
      highlights: [],
    });
  };

  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase();
    if (!q) return activeProducts;
    return activeProducts.filter(
      (p) =>
        p.name.toLowerCase().includes(q) ||
        p.hsnCode.includes(q) ||
        p.packs.some((pk) => pk.label.toLowerCase().includes(q) || pk.barcode.toLowerCase().includes(q)),
    );
  }, [activeProducts, search]);

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Products, Pricing Tiers & Barcode Labels"
        subtitle="Manage Retail/Wholesale/Distributor pricing, GST %, per-branch stock, and printable barcode sheets"
        actions={
          <>
            <button
              type="button"
              onClick={async () =>
                setPdfPreview(await generateBarcodeLabelsPdf({ products: activeProducts, profile, grid: '2x6' }))
              }
              className="inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-2.5 py-1.5 text-xs font-bold text-slate-700"
            >
              <QrCode className="h-3.5 w-3.5" /> Barcodes 2×6
            </button>
            <button
              type="button"
              onClick={async () =>
                setPdfPreview(await generateBarcodeLabelsPdf({ products: activeProducts, profile, grid: '3x8' }))
              }
              className="inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-2.5 py-1.5 text-xs font-bold text-slate-700"
            >
              <QrCode className="h-3.5 w-3.5" /> Barcodes 3×8
            </button>
            <button
              type="button"
              onClick={() => exportProductsExcel(activeProducts)}
              className="inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-2.5 py-1.5 text-xs font-bold text-slate-700"
            >
              <Download className="h-3.5 w-3.5" /> Excel
            </button>
            <button
              type="button"
              onClick={openNewProduct}
              className="od-primary-bg inline-flex items-center gap-1 rounded-lg px-3 py-1.5 text-xs font-bold text-white"
            >
              <Plus className="h-3.5 w-3.5" /> Add Product
            </button>
          </>
        }
      />

      <div className="rounded-xl border border-slate-200 bg-white p-3">
        <input
          type="text"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          placeholder="Search product, HSN, pack or barcode..."
          className="od-input max-w-md"
        />
      </div>

      <div className="grid grid-cols-1 gap-3 lg:grid-cols-2">
        {filtered.map((p) => (
          <div key={p.id} className="rounded-xl border border-slate-200 bg-white p-4">
            <div className="flex items-start justify-between gap-2">
              <div>
                <div className="flex items-center gap-2">
                  <h3 className="text-sm font-bold text-slate-900">{p.name}</h3>
                  <StatusBadge label={p.active ? 'Active' : 'Inactive'} tone={p.active ? 'green' : 'slate'} />
                </div>
                <div className="mt-0.5 text-[11px] text-slate-500">
                  Origin: {p.origin || '-'} · HSN: {p.hsnCode} · GST {p.gstPercent}% ({p.gstInclusive ? 'Incl.' : 'Excl.'})
                </div>
              </div>
              <div className="flex gap-1.5">
                <button
                  type="button"
                  onClick={() => setEditProd({ ...p, packs: p.packs.map((x) => ({ ...x, branchStocks: { ...x.branchStocks } })) })}
                  className="rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-bold text-slate-700"
                >
                  Edit
                </button>
                <button
                  type="button"
                  onClick={() => setDeleteTarget(p)}
                  className="rounded-lg p-1 text-slate-400 hover:bg-rose-50 hover:text-rose-600"
                >
                  <Trash2 className="h-3.5 w-3.5" />
                </button>
              </div>
            </div>

            <div className="mt-3 space-y-2">
              {p.packs.map((pk) => (
                <div
                  key={pk.label}
                  className="flex flex-wrap items-center justify-between gap-2 rounded-lg border border-slate-100 bg-slate-50 px-3 py-2 text-xs"
                >
                  <div>
                    <div className="font-bold text-slate-800">
                      {pk.label} · Retail ₹{pk.price} · Wholesale ₹{pk.wholesalePrice} · Dist ₹{pk.distributorPrice}
                    </div>
                    <div className="text-[10px] text-slate-500">
                      COGS: ₹{pk.unitCogs} · Barcode: {pk.barcode || 'Auto'} · Total Stock:{' '}
                      <strong className={pk.finishedStock <= 5 ? 'text-rose-600' : 'text-teal-700'}>
                        {pk.finishedStock}
                      </strong>
                    </div>
                    {activeUnits.length > 1 && (
                      <div className="mt-1 flex flex-wrap gap-1.5 text-[10px]">
                        {activeUnits.map((u) => (
                          <span key={u.id} className="rounded bg-white px-1.5 py-0.5 text-slate-600 border border-slate-200">
                            {u.code}: {packStockForUnit(pk, u.id)}
                          </span>
                        ))}
                      </div>
                    )}
                  </div>
                  <button
                    type="button"
                    onClick={() => {
                      const uId = activeUnits[0]?.id || 'unit_main';
                      setStockModal({ prod: p, pack: pk });
                      setStockUnitId(uId);
                      setStockQty(String(packStockForUnit(pk, uId)));
                    }}
                    className="rounded-lg border border-teal-200 bg-white px-2.5 py-1 text-[11px] font-bold text-teal-800 hover:bg-teal-50"
                  >
                    Adjust Stock
                  </button>
                </div>
              ))}
            </div>
          </div>
        ))}
      </div>

      {/* Product Editor Modal */}
      <Modal
        open={Boolean(editProd)}
        onClose={() => setEditProd(null)}
        title={editProd?.id ? 'Edit Product' : 'Add Product'}
        maxWidth="max-w-2xl"
      >
        {editProd && (
          <div className="space-y-3 text-xs">
            <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
              <div>
                <label className="mb-1 block font-semibold">Product Name *</label>
                <input
                  value={editProd.name}
                  onChange={(e) => setEditProd({ ...editProd, name: e.target.value })}
                  className="od-input"
                />
              </div>
              <div>
                <label className="mb-1 block font-semibold">Origin / Category</label>
                <input
                  value={editProd.origin}
                  onChange={(e) => setEditProd({ ...editProd, origin: e.target.value })}
                  className="od-input"
                />
              </div>
              <div>
                <label className="mb-1 block font-semibold">HSN Code</label>
                <input
                  value={editProd.hsnCode}
                  onChange={(e) => setEditProd({ ...editProd, hsnCode: e.target.value })}
                  className="od-input"
                />
              </div>
              <div className="grid grid-cols-2 gap-2">
                <div>
                  <label className="mb-1 block font-semibold">GST %</label>
                  <input
                    type="number"
                    value={editProd.gstPercent}
                    onChange={(e) => setEditProd({ ...editProd, gstPercent: Number(e.target.value) || 0 })}
                    className="od-input"
                  />
                </div>
                <div className="flex items-end pb-1.5">
                  <label className="flex items-center gap-1.5 font-semibold">
                    <input
                      type="checkbox"
                      checked={editProd.gstInclusive}
                      onChange={(e) => setEditProd({ ...editProd, gstInclusive: e.target.checked })}
                    />
                    GST Inclusive
                  </label>
                </div>
              </div>
            </div>

            <div className="space-y-2">
              <div className="flex items-center justify-between">
                <span className="font-bold text-slate-800">Pack Variants</span>
                <button
                  type="button"
                  onClick={() =>
                    setEditProd({
                      ...editProd,
                      packs: [
                        ...editProd.packs,
                        {
                          label: '500g',
                          price: 0,
                          wholesalePrice: 0,
                          distributorPrice: 0,
                          wholesaleMinQty: 10,
                          barcode: '',
                          taxNote: '',
                          deliveryCharge: 0,
                          unitCogs: 0,
                          finishedStock: 0,
                          branchStocks: { unit_main: 0 },
                        },
                      ],
                    })
                  }
                  className="rounded border border-slate-300 px-2 py-0.5 font-bold"
                >
                  + Add Pack
                </button>
              </div>
              {editProd.packs.map((pk, idx) => (
                <div key={idx} className="grid grid-cols-2 gap-2 rounded-lg border border-slate-200 bg-slate-50 p-2.5 sm:grid-cols-6">
                  <div>
                    <label className="block text-[10px] font-semibold">Label</label>
                    <input
                      value={pk.label}
                      onChange={(e) => {
                        const packs = [...editProd.packs];
                        packs[idx] = { ...pk, label: e.target.value };
                        setEditProd({ ...editProd, packs });
                      }}
                      className="od-input"
                    />
                  </div>
                  <div>
                    <label className="block text-[10px] font-semibold">Retail ₹</label>
                    <input
                      type="number"
                      value={pk.price}
                      onChange={(e) => {
                        const packs = [...editProd.packs];
                        packs[idx] = { ...pk, price: Number(e.target.value) || 0 };
                        setEditProd({ ...editProd, packs });
                      }}
                      className="od-input"
                    />
                  </div>
                  <div>
                    <label className="block text-[10px] font-semibold">Whl ₹</label>
                    <input
                      type="number"
                      value={pk.wholesalePrice}
                      onChange={(e) => {
                        const packs = [...editProd.packs];
                        packs[idx] = { ...pk, wholesalePrice: Number(e.target.value) || 0 };
                        setEditProd({ ...editProd, packs });
                      }}
                      className="od-input"
                    />
                  </div>
                  <div>
                    <label className="block text-[10px] font-semibold">Dist ₹</label>
                    <input
                      type="number"
                      value={pk.distributorPrice}
                      onChange={(e) => {
                        const packs = [...editProd.packs];
                        packs[idx] = { ...pk, distributorPrice: Number(e.target.value) || 0 };
                        setEditProd({ ...editProd, packs });
                      }}
                      className="od-input"
                    />
                  </div>
                  <div>
                    <label className="block text-[10px] font-semibold">COGS ₹</label>
                    <input
                      type="number"
                      value={pk.unitCogs}
                      onChange={(e) => {
                        const packs = [...editProd.packs];
                        packs[idx] = { ...pk, unitCogs: Number(e.target.value) || 0 };
                        setEditProd({ ...editProd, packs });
                      }}
                      className="od-input"
                    />
                  </div>
                  <div>
                    <label className="block text-[10px] font-semibold">Barcode</label>
                    <input
                      value={pk.barcode}
                      onChange={(e) => {
                        const packs = [...editProd.packs];
                        packs[idx] = { ...pk, barcode: e.target.value };
                        setEditProd({ ...editProd, packs });
                      }}
                      className="od-input"
                    />
                  </div>
                </div>
              ))}
            </div>

            <div className="flex justify-end gap-2 pt-2">
              <button type="button" onClick={() => setEditProd(null)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
                Cancel
              </button>
              <button
                type="button"
                disabled={isBusy('save_prod')}
                onClick={async () => {
                  if (!editProd.name.trim()) {
                    showToast('Enter product name', true);
                    return;
                  }
                  if (editProd.id) {
                    setSaveConfirmOpen(true);
                    return;
                  }
                  await runLocked('save_prod', async () => {
                    await saveProduct(editProd);
                    showToast('Product saved');
                    setEditProd(null);
                  });
                }}
                className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
              >
                {isBusy('save_prod') ? 'Saving...' : 'Save Product'}
              </button>
            </div>
          </div>
        )}
      </Modal>

      {/* Unit Stock Adjust Modal */}
      <Modal
        open={Boolean(stockModal)}
        onClose={() => setStockModal(null)}
        title={`Adjust Stock — ${stockModal?.prod.name} (${stockModal?.pack.label})`}
        maxWidth="max-w-sm"
      >
        {stockModal && (
          <div className="space-y-3 text-xs">
            <div>
              <label className="mb-1 block font-semibold">Business Unit / Branch</label>
              <select
                value={stockUnitId}
                onChange={(e) => {
                  setStockUnitId(e.target.value);
                  setStockQty(String(packStockForUnit(stockModal.pack, e.target.value)));
                }}
                className="od-input"
              >
                {activeUnits.map((u) => (
                  <option key={u.id} value={u.id}>
                    {u.name}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label className="mb-1 block font-semibold">New Closing Qty in Unit</label>
              <input type="number" value={stockQty} onChange={(e) => setStockQty(e.target.value)} className="od-input" />
            </div>
            <div>
              <label className="mb-1 block font-semibold">Reason</label>
              <input value={stockReason} onChange={(e) => setStockReason(e.target.value)} className="od-input" />
            </div>
            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setStockModal(null)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
                Cancel
              </button>
              <button
                type="button"
                disabled={isBusy('adj_stock')}
                onClick={() => setAdjConfirmOpen(true)}
                className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
              >
                Update Stock
              </button>
            </div>
          </div>
        )}
      </Modal>

      <ConfirmDialog
        open={saveConfirmOpen && Boolean(editProd)}
        title="Save Product Changes?"
        message={`Update catalog details and pricing tiers for ${editProd?.name || 'this product'}?`}
        confirmLabel="Save Changes"
        onConfirm={async () => {
          if (!editProd) return;
          await saveProduct(editProd);
          showToast('Product updated');
          setEditProd(null);
        }}
        onCancel={() => setSaveConfirmOpen(false)}
      />

      <ConfirmDialog
        open={adjConfirmOpen && Boolean(stockModal)}
        title="Confirm Stock Adjustment?"
        message={`Set closing stock for ${stockModal?.prod.name} (${stockModal?.pack.label}) to ${Number(stockQty) || 0}?`}
        confirmLabel="Apply Stock"
        onConfirm={async () => {
          if (!stockModal) return;
          const u = activeUnits.find((x) => x.id === stockUnitId);
          await adjustProductUnitStock({
            productId: stockModal.prod.id,
            packLabel: stockModal.pack.label,
            unitId: stockUnitId,
            unitName: u?.name || stockUnitId,
            newQty: Number(stockQty) || 0,
            reason: stockReason,
          });
          showToast('Unit stock updated');
          setStockModal(null);
        }}
        onCancel={() => setAdjConfirmOpen(false)}
      />

      <ConfirmDialog
        open={Boolean(deleteTarget)}
        title="Delete Product?"
        message={`Move ${deleteTarget?.name} to Recycle Bin?`}
        danger
        onConfirm={async () => {
          if (deleteTarget) {
            await softDeleteProduct(deleteTarget.id);
            showToast('Product moved to Bin');
          }
        }}
        onCancel={() => setDeleteTarget(null)}
      />

      <PdfPreviewModal pdf={pdfPreview} onClose={() => setPdfPreview(null)} />
    </div>
  );
};

// ============================================================================
// 2. Raw Materials Inventory Screen
// ============================================================================
export const RawMaterialsScreen: React.FC = () => {
  const { rawMaterials, saveRawMaterial, adjustRawMaterialStock, softDeleteRawMaterial, showToast } = useDataStore();
  const active = useMemo(() => rawMaterials.filter((r) => !r.isDeleted), [rawMaterials]);

  const [editMat, setEditMat] = useState<RawMaterialModel | null>(null);
  const [adjMat, setAdjMat] = useState<RawMaterialModel | null>(null);
  const [adjDelta, setAdjDelta] = useState('0');
  const [adjNotes, setAdjNotes] = useState('Manual stock count');
  const [deleteTarget, setDeleteTarget] = useState<RawMaterialModel | null>(null);
  const [saveConfirmOpen, setSaveConfirmOpen] = useState(false);
  const [adjConfirmOpen, setAdjConfirmOpen] = useState(false);
  const { isBusy, runLocked } = useActionLock();

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Raw Materials Inventory"
        subtitle="Track spices, oils, fish, packaging jars, weighted average cost & low-stock alerts"
        actions={
          <button
            type="button"
            onClick={() =>
              setEditMat({
                id: '',
                name: '',
                sku: '',
                unit: 'kg',
                category: 'Ingredients',
                hsnCode: '0910',
                gstPercent: 5,
                currentStock: 0,
                weightedAvgCost: 0,
                reorderLevel: 5,
                preferredSupplierId: '',
                preferredSupplierName: '',
                notes: '',
                isDeleted: false,
                deletedAt: null,
                createdAt: new Date(),
              })
            }
            className="od-primary-bg inline-flex items-center gap-1 rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
          >
            <Plus className="h-3.5 w-3.5" /> Add Raw Material
          </button>
        }
      />

      <div className="overflow-hidden rounded-xl border border-slate-200 bg-white">
        <table className="w-full text-left text-xs">
          <thead className="border-b border-slate-200 bg-slate-50 text-[11px] uppercase text-slate-500">
            <tr>
              <th className="px-3 py-2.5">Material</th>
              <th className="px-3 py-2.5">Category</th>
              <th className="px-3 py-2.5 text-right">Stock</th>
              <th className="px-3 py-2.5 text-right">Avg Cost</th>
              <th className="px-3 py-2.5 text-right">Reorder At</th>
              <th className="px-3 py-2.5 text-right">Actions</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-100">
            {active.length === 0 ? (
              <tr>
                <td colSpan={6} className="py-10 text-center text-slate-400">
                  No raw materials added yet.
                </td>
              </tr>
            ) : (
              active.map((m) => {
                const isLow = m.reorderLevel > 0 && m.currentStock <= m.reorderLevel;
                return (
                  <tr key={m.id}>
                    <td className="px-3 py-2.5 font-bold text-slate-900">
                      {m.name} {m.sku && <span className="font-mono text-[10px] text-slate-400">({m.sku})</span>}
                    </td>
                    <td className="px-3 py-2.5 text-slate-500">{m.category}</td>
                    <td className="px-3 py-2.5 text-right font-bold">
                      <span className={isLow ? 'text-rose-600' : 'text-slate-900'}>
                        {m.currentStock} {m.unit}
                      </span>
                    </td>
                    <td className="px-3 py-2.5 text-right">₹{m.weightedAvgCost.toFixed(2)}/{m.unit}</td>
                    <td className="px-3 py-2.5 text-right text-slate-500">
                      {m.reorderLevel} {m.unit}
                    </td>
                    <td className="px-3 py-2.5 text-right space-x-1.5">
                      <button
                        type="button"
                        onClick={() => {
                          setAdjMat(m);
                          setAdjDelta('0');
                        }}
                        className="rounded border border-slate-200 px-2 py-0.5 font-bold text-teal-800"
                      >
                        +/- Stock
                      </button>
                      <button
                        type="button"
                        onClick={() => setEditMat(m)}
                        className="rounded border border-slate-200 px-2 py-0.5 font-bold text-slate-700"
                      >
                        Edit
                      </button>
                      <button
                        type="button"
                        onClick={() => setDeleteTarget(m)}
                        className="text-rose-600 hover:underline"
                      >
                        Del
                      </button>
                    </td>
                  </tr>
                );
              })
            )}
          </tbody>
        </table>
      </div>

      <Modal open={Boolean(editMat)} onClose={() => setEditMat(null)} title="Raw Material Details" maxWidth="max-w-lg">
        {editMat && (
          <div className="space-y-3 text-xs">
            <div className="grid grid-cols-2 gap-2">
              <div className="col-span-2">
                <label className="mb-1 block font-semibold">Material Name *</label>
                <input
                  value={editMat.name}
                  onChange={(e) => setEditMat({ ...editMat, name: e.target.value })}
                  className="od-input"
                />
              </div>
              <div>
                <label className="mb-1 block font-semibold">Base Unit</label>
                <select
                  value={editMat.unit}
                  onChange={(e) => setEditMat({ ...editMat, unit: e.target.value })}
                  className="od-input"
                >
                  {RAW_UNITS.map((u) => (
                    <option key={u} value={u}>
                      {u}
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label className="mb-1 block font-semibold">Category</label>
                <input
                  value={editMat.category}
                  onChange={(e) => setEditMat({ ...editMat, category: e.target.value })}
                  className="od-input"
                />
              </div>
              <div>
                <label className="mb-1 block font-semibold">Opening / Current Stock</label>
                <input
                  type="number"
                  value={editMat.currentStock}
                  onChange={(e) => setEditMat({ ...editMat, currentStock: Number(e.target.value) || 0 })}
                  className="od-input"
                />
              </div>
              <div>
                <label className="mb-1 block font-semibold">Avg Cost (₹/{editMat.unit})</label>
                <input
                  type="number"
                  value={editMat.weightedAvgCost}
                  onChange={(e) => setEditMat({ ...editMat, weightedAvgCost: Number(e.target.value) || 0 })}
                  className="od-input"
                />
              </div>
              <div>
                <label className="mb-1 block font-semibold">Reorder Alert Level</label>
                <input
                  type="number"
                  value={editMat.reorderLevel}
                  onChange={(e) => setEditMat({ ...editMat, reorderLevel: Number(e.target.value) || 0 })}
                  className="od-input"
                />
              </div>
              <div>
                <label className="mb-1 block font-semibold">HSN Code</label>
                <input
                  value={editMat.hsnCode}
                  onChange={(e) => setEditMat({ ...editMat, hsnCode: e.target.value })}
                  className="od-input"
                />
              </div>
            </div>
            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setEditMat(null)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
                Cancel
              </button>
              <button
                type="button"
                disabled={isBusy('save_raw')}
                onClick={async () => {
                  if (!editMat.name.trim()) {
                    showToast('Enter material name', true);
                    return;
                  }
                  if (editMat.id) {
                    setSaveConfirmOpen(true);
                    return;
                  }
                  await runLocked('save_raw', async () => {
                    await saveRawMaterial(editMat);
                    showToast('Raw material saved');
                    setEditMat(null);
                  });
                }}
                className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
              >
                {isBusy('save_raw') ? 'Saving...' : 'Save Material'}
              </button>
            </div>
          </div>
        )}
      </Modal>

      <Modal open={Boolean(adjMat)} onClose={() => setAdjMat(null)} title={`Adjust Stock: ${adjMat?.name}`} maxWidth="max-w-sm">
        {adjMat && (
          <div className="space-y-3 text-xs">
            <p className="text-slate-600">
              Current Stock: <strong>{adjMat.currentStock} {adjMat.unit}</strong>. Enter positive (+5) or negative (-2) delta.
            </p>
            <input type="number" value={adjDelta} onChange={(e) => setAdjDelta(e.target.value)} className="od-input" />
            <input value={adjNotes} onChange={(e) => setAdjNotes(e.target.value)} placeholder="Notes" className="od-input" />
            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setAdjMat(null)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
                Cancel
              </button>
              <button
                type="button"
                onClick={() => setAdjConfirmOpen(true)}
                className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white"
              >
                Apply
              </button>
            </div>
          </div>
        )}
      </Modal>

      <ConfirmDialog
        open={saveConfirmOpen && Boolean(editMat)}
        title="Save Raw Material Changes?"
        message={`Update details for ${editMat?.name || 'this material'}?`}
        confirmLabel="Save Changes"
        onConfirm={async () => {
          if (!editMat) return;
          await saveRawMaterial(editMat);
          showToast('Raw material updated');
          setEditMat(null);
        }}
        onCancel={() => setSaveConfirmOpen(false)}
      />

      <ConfirmDialog
        open={adjConfirmOpen && Boolean(adjMat)}
        title="Apply Raw Stock Adjustment?"
        message={`Adjust ${adjMat?.name} by ${Number(adjDelta) || 0} ${adjMat?.unit || ''}?`}
        confirmLabel="Apply"
        onConfirm={async () => {
          if (!adjMat) return;
          await adjustRawMaterialStock(adjMat.id, Number(adjDelta) || 0, adjNotes);
          showToast('Stock adjusted');
          setAdjMat(null);
        }}
        onCancel={() => setAdjConfirmOpen(false)}
      />

      <ConfirmDialog
        open={Boolean(deleteTarget)}
        title="Delete Raw Material?"
        message={`Move ${deleteTarget?.name} to Recycle Bin?`}
        confirmLabel="Move to Bin"
        danger
        onConfirm={async () => {
          if (!deleteTarget) return;
          await softDeleteRawMaterial(deleteTarget.id);
          showToast('Raw material moved to Bin');
        }}
        onCancel={() => setDeleteTarget(null)}
      />
    </div>
  );
};

// ============================================================================
// 3. Production & BOM Manufacturing Screen
// ============================================================================
export const ProductionScreen: React.FC = () => {
  const {
    products,
    rawMaterials,
    boms,
    productionBatches,
    saveProductBom,
    saveProductionBatch,
    showToast,
  } = useDataStore();

  const activeProds = useMemo(() => products.filter((p) => !p.isDeleted), [products]);
  const activeRaws = useMemo(() => rawMaterials.filter((r) => !r.isDeleted), [rawMaterials]);
  const activeBoms = useMemo(() => boms.filter((b) => !b.isDeleted), [boms]);
  const activeBatches = useMemo(() => productionBatches.filter((b) => !b.isDeleted), [productionBatches]);

  const [tab, setTab] = useState<'batches' | 'boms'>('batches');
  const [bomModal, setBomModal] = useState<ProductBomModel | null>(null);
  const [batchOpen, setBatchOpen] = useState(false);

  const [selectedBomId, setSelectedBomId] = useState('');
  const [plannedQty, setPlannedQty] = useState('50');
  const [producedQty, setProducedQty] = useState('50');
  const [wastageQty, setWastageQty] = useState('0');
  const [expiryDays, setExpiryDays] = useState('180');
  const [batchNotes, setBatchNotes] = useState('');
  const [bomSaveConfirm, setBomSaveConfirm] = useState(false);
  const { isBusy, runLocked } = useActionLock();

  const selectedBom = activeBoms.find((b) => b.id === selectedBomId) || activeBoms[0] || null;
  const plan = useMemo(
    () =>
      previewBatchPlan({
        bom: selectedBom,
        rawMaterials: activeRaws,
        plannedQty: Number(plannedQty) || 0,
        producedQty: Number(producedQty) || 0,
      }),
    [selectedBom, activeRaws, plannedQty, producedQty],
  );

  const handleRunBatch = async () => {
    if (!selectedBom || (Number(producedQty) || 0) <= 0) {
      showToast('Select a BOM recipe and enter produced qty > 0', true);
      return;
    }
    const now = new Date();
    const expDays = Number(expiryDays) || 0;
    const expDate = expDays > 0 ? new Date(now.getTime() + expDays * 86400000) : null;
    const batch: ProductionBatchModel = {
      id: '',
      batchCode: `B-${now.getFullYear().toString().slice(-2)}${String(now.getMonth() + 1).padStart(2, '0')}${String(
        now.getDate(),
      ).padStart(2, '0')}-${Math.floor(100 + Math.random() * 899)}`,
      productId: selectedBom.productId,
      productName: selectedBom.productName,
      packLabel: selectedBom.packLabel,
      plannedQty: Number(plannedQty) || 0,
      producedQty: Number(producedQty) || 0,
      wastageQty: Number(wastageQty) || 0,
      rawCostTotal: plan.rawCostTotal,
      overheadCostTotal: plan.overheadCostTotal,
      totalBatchCost: plan.totalBatchCost,
      unitCogs: plan.unitCogs,
      consumedIngredients: plan.consumedSnapshots,
      status: 'Completed',
      notes: batchNotes,
      stockSynced: false,
      isDeleted: false,
      deletedAt: null,
      mfgDate: now,
      expiryDate: expDate,
      createdAt: now,
    };
    await runLocked('run_batch', async () => {
      await saveProductionBatch(batch);
      showToast(`Batch ${batch.batchCode} completed — Unit COGS ₹${batch.unitCogs.toFixed(2)}`);
      setBatchOpen(false);
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Production, BOM Recipes & Batch Costing"
        subtitle="Deduct raw material ingredients automatically, credit finished Main Unit stock & update pack COGS"
        actions={
          <>
            <button
              type="button"
              onClick={() => {
                const p = activeProds[0];
                const pk = p?.packs[0];
                setBomModal({
                  id: '',
                  productId: p?.id || '',
                  productName: p?.name || '',
                  packLabel: pk?.label || '',
                  yieldQty: 10,
                  overheadCostPerPack: 15,
                  ingredients: [],
                  notes: '',
                  isDeleted: false,
                  deletedAt: null,
                  updatedAt: new Date(),
                });
              }}
              className="inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700"
            >
              <Plus className="h-3.5 w-3.5" /> New BOM Recipe
            </button>
            <button
              type="button"
              onClick={() => {
                if (activeBoms.length > 0 && !selectedBomId) setSelectedBomId(activeBoms[0].id);
                setBatchOpen(true);
              }}
              className="od-primary-bg inline-flex items-center gap-1 rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
            >
              <Factory className="h-3.5 w-3.5" /> Execute Production Batch
            </button>
          </>
        }
      />

      <div className="flex gap-2">
        <button
          type="button"
          onClick={() => setTab('batches')}
          className={`rounded-lg px-3.5 py-1.5 text-xs font-bold ${
            tab === 'batches' ? 'od-primary-bg text-white' : 'border border-slate-200 bg-white text-slate-700'
          }`}
        >
          Production Batches ({activeBatches.length})
        </button>
        <button
          type="button"
          onClick={() => setTab('boms')}
          className={`rounded-lg px-3.5 py-1.5 text-xs font-bold ${
            tab === 'boms' ? 'od-primary-bg text-white' : 'border border-slate-200 bg-white text-slate-700'
          }`}
        >
          BOM Recipes ({activeBoms.length})
        </button>
      </div>

      {tab === 'batches' ? (
        <div className="space-y-2.5">
          {activeBatches.length === 0 ? (
            <div className="rounded-xl border border-slate-200 bg-white py-12 text-center text-xs text-slate-400">
              No production batches executed yet.
            </div>
          ) : (
            activeBatches.map((b) => (
              <div key={b.id} className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white p-3.5">
                <div>
                  <div className="flex items-center gap-2">
                    <span className="font-mono text-xs font-extrabold text-teal-800">{b.batchCode}</span>
                    <span className="text-xs font-bold text-slate-900">
                      {b.productName} ({b.packLabel})
                    </span>
                    <StatusBadge label={`Produced: ${b.producedQty}`} tone="green" />
                  </div>
                  <div className="mt-1 text-[11px] text-slate-500">
                    Mfg: {b.mfgDate.toLocaleDateString('en-IN')} · Expiry:{' '}
                    {b.expiryDate ? b.expiryDate.toLocaleDateString('en-IN') : 'N/A'} · Wastage: {b.wastageQty}
                  </div>
                </div>
                <div className="text-right text-xs">
                  <div className="font-extrabold text-slate-900">Batch Cost: ₹{b.totalBatchCost.toFixed(2)}</div>
                  <div className="text-[11px] font-bold text-teal-700">Unit COGS: ₹{b.unitCogs.toFixed(2)}</div>
                </div>
              </div>
            ))
          )}
        </div>
      ) : (
        <div className="grid grid-cols-1 gap-3 md:grid-cols-2">
          {activeBoms.map((bom) => (
            <div key={bom.id} className="rounded-xl border border-slate-200 bg-white p-4">
              <div className="flex items-center justify-between">
                <div>
                  <div className="text-sm font-bold text-slate-900">
                    {bom.productName} ({bom.packLabel})
                  </div>
                  <div className="text-[11px] text-slate-500">
                    Yield: {bom.yieldQty} packs · Overhead: ₹{bom.overheadCostPerPack}/pack
                  </div>
                </div>
                <button
                  type="button"
                  onClick={() => setBomModal(bom)}
                  className="rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-bold"
                >
                  Edit
                </button>
              </div>
              <div className="mt-2 space-y-1 text-xs text-slate-600">
                {bom.ingredients.map((ing, i) => (
                  <div key={i}>
                    • {ing.rawMaterialName}: {ing.qtyRequired} {ing.unit}
                  </div>
                ))}
              </div>
            </div>
          ))}
        </div>
      )}

      {/* BOM Modal */}
      <Modal open={Boolean(bomModal)} onClose={() => setBomModal(null)} title="Bill of Materials (BOM) Recipe" maxWidth="max-w-xl">
        {bomModal && (
          <div className="space-y-3 text-xs">
            <div className="grid grid-cols-2 gap-2">
              <div>
                <label className="mb-1 block font-semibold">Finished Product</label>
                <select
                  value={bomModal.productId}
                  onChange={(e) => {
                    const p = activeProds.find((x) => x.id === e.target.value);
                    setBomModal({
                      ...bomModal,
                      productId: e.target.value,
                      productName: p?.name || '',
                      packLabel: p?.packs[0]?.label || '',
                    });
                  }}
                  className="od-input"
                >
                  {activeProds.map((p) => (
                    <option key={p.id} value={p.id}>
                      {p.name}
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label className="mb-1 block font-semibold">Pack Variant</label>
                <select
                  value={bomModal.packLabel}
                  onChange={(e) => setBomModal({ ...bomModal, packLabel: e.target.value })}
                  className="od-input"
                >
                  {(activeProds.find((x) => x.id === bomModal.productId)?.packs || []).map((pk) => (
                    <option key={pk.label} value={pk.label}>
                      {pk.label}
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label className="mb-1 block font-semibold">Standard Yield (Packs)</label>
                <input
                  type="number"
                  value={bomModal.yieldQty}
                  onChange={(e) => setBomModal({ ...bomModal, yieldQty: Number(e.target.value) || 1 })}
                  className="od-input"
                />
              </div>
              <div>
                <label className="mb-1 block font-semibold">Overhead / Packaging ₹ per pack</label>
                <input
                  type="number"
                  value={bomModal.overheadCostPerPack}
                  onChange={(e) =>
                    setBomModal({ ...bomModal, overheadCostPerPack: Number(e.target.value) || 0 })
                  }
                  className="od-input"
                />
              </div>
            </div>

            <div>
              <div className="mb-1 flex items-center justify-between">
                <span className="font-bold">Ingredients</span>
                <button
                  type="button"
                  onClick={() => {
                    const rm = activeRaws[0];
                    if (!rm) {
                      showToast('Add raw materials first', true);
                      return;
                    }
                    const next: BomIngredient = {
                      rawMaterialId: rm.id,
                      rawMaterialName: rm.name,
                      qtyRequired: 1,
                      unit: rm.unit,
                    };
                    setBomModal({ ...bomModal, ingredients: [...bomModal.ingredients, next] });
                  }}
                  className="rounded border border-slate-300 px-2 py-0.5 font-bold"
                >
                  + Add Ingredient
                </button>
              </div>
              <div className="space-y-1.5">
                {bomModal.ingredients.map((ing, idx) => (
                  <div key={idx} className="flex gap-1.5">
                    <select
                      value={ing.rawMaterialId}
                      onChange={(e) => {
                        const rm = activeRaws.find((x) => x.id === e.target.value);
                        const list = [...bomModal.ingredients];
                        list[idx] = {
                          ...ing,
                          rawMaterialId: e.target.value,
                          rawMaterialName: rm?.name || '',
                          unit: rm?.unit || ing.unit,
                        };
                        setBomModal({ ...bomModal, ingredients: list });
                      }}
                      className="od-input flex-1"
                    >
                      {activeRaws.map((rm) => (
                        <option key={rm.id} value={rm.id}>
                          {rm.name} ({rm.unit})
                        </option>
                      ))}
                    </select>
                    <input
                      type="number"
                      value={ing.qtyRequired}
                      onChange={(e) => {
                        const list = [...bomModal.ingredients];
                        list[idx] = { ...ing, qtyRequired: Number(e.target.value) || 0 };
                        setBomModal({ ...bomModal, ingredients: list });
                      }}
                      className="od-input w-20"
                    />
                    <select
                      value={ing.unit}
                      onChange={(e) => {
                        const list = [...bomModal.ingredients];
                        list[idx] = { ...ing, unit: e.target.value };
                        setBomModal({ ...bomModal, ingredients: list });
                      }}
                      className="od-input w-20"
                    >
                      {RAW_UNITS.map((u) => (
                        <option key={u} value={u}>
                          {u}
                        </option>
                      ))}
                    </select>
                  </div>
                ))}
              </div>
            </div>

            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setBomModal(null)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
                Cancel
              </button>
              <button
                type="button"
                disabled={isBusy('save_bom')}
                onClick={async () => {
                  if (bomModal.id) {
                    setBomSaveConfirm(true);
                    return;
                  }
                  await runLocked('save_bom', async () => {
                    await saveProductBom(bomModal);
                    showToast('BOM recipe saved');
                    setBomModal(null);
                  });
                }}
                className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
              >
                {isBusy('save_bom') ? 'Saving...' : 'Save BOM'}
              </button>
            </div>
          </div>
        )}
      </Modal>

      <ConfirmDialog
        open={bomSaveConfirm && Boolean(bomModal)}
        title="Save BOM Recipe Changes?"
        message={`Update recipe ingredients and costing for ${bomModal?.productName} (${bomModal?.packLabel})?`}
        confirmLabel="Save BOM"
        onConfirm={async () => {
          if (!bomModal) return;
          await saveProductBom(bomModal);
          showToast('BOM recipe updated');
          setBomModal(null);
        }}
        onCancel={() => setBomSaveConfirm(false)}
      />

      {/* Run Production Batch Modal */}
      <Modal open={batchOpen} onClose={() => setBatchOpen(false)} title="Execute Production Batch" maxWidth="max-w-lg">
        <div className="space-y-3 text-xs">
          <div>
            <label className="mb-1 block font-semibold">Select BOM Recipe</label>
            <select
              value={selectedBom?.id || ''}
              onChange={(e) => setSelectedBomId(e.target.value)}
              className="od-input"
            >
              {activeBoms.map((b) => (
                <option key={b.id} value={b.id}>
                  {b.productName} ({b.packLabel})
                </option>
              ))}
            </select>
          </div>
          <div className="grid grid-cols-2 gap-2">
            <div>
              <label className="mb-1 block font-semibold">Planned Qty</label>
              <input type="number" value={plannedQty} onChange={(e) => setPlannedQty(e.target.value)} className="od-input" />
            </div>
            <div>
              <label className="mb-1 block font-semibold">Actual Produced Qty</label>
              <input type="number" value={producedQty} onChange={(e) => setProducedQty(e.target.value)} className="od-input" />
            </div>
            <div>
              <label className="mb-1 block font-semibold">Wastage Qty</label>
              <input type="number" value={wastageQty} onChange={(e) => setWastageQty(e.target.value)} className="od-input" />
            </div>
            <div>
              <label className="mb-1 block font-semibold">Shelf Life (Days)</label>
              <input type="number" value={expiryDays} onChange={(e) => setExpiryDays(e.target.value)} className="od-input" />
            </div>
          </div>
          {plan.checks.length > 0 && (
            <div className="rounded-lg bg-slate-50 p-2.5">
              <div className="mb-1 font-bold">Required Raw Materials:</div>
              {plan.checks.map((c, idx) => (
                <div key={idx} className="flex justify-between text-[11px]">
                  <span>{c.rawMaterial?.name || c.ingredient.rawMaterialName}</span>
                  <span className={c.hasShortage ? 'font-bold text-rose-600' : 'text-emerald-700'}>
                    Need {c.requiredInRawUnit} / Avail {c.availableInRawUnit} {c.rawMaterial?.unit}
                  </span>
                </div>
              ))}
              <div className="mt-2 border-t border-slate-200 pt-1 font-bold">
                Estimated Batch Cost: ₹{plan.totalBatchCost.toFixed(2)} · Unit COGS: ₹{plan.unitCogs.toFixed(2)}
              </div>
            </div>
          )}
          <input value={batchNotes} onChange={(e) => setBatchNotes(e.target.value)} placeholder="Batch remarks" className="od-input" />
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setBatchOpen(false)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('run_batch')}
              onClick={handleRunBatch}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('run_batch') ? 'Completing...' : 'Complete Batch'}
            </button>
          </div>
        </div>
      </Modal>
    </div>
  );
};

// ============================================================================
// 4. Stock Valuation & Movement Ledger Screen
// ============================================================================
export const StockLedgerScreen: React.FC = () => {
  const { rawMaterials, products, orders, stockMovements } = useDataStore();
  const [filterType, setFilterType] = useState<'all' | 'raw' | 'finished'>('all');

  const valuation = useMemo(
    () => buildInventorySummary({ rawMaterials, products, orders, movements: stockMovements }),
    [rawMaterials, products, orders, stockMovements],
  );

  const movements = useMemo(
    () => stockMovements.filter((m) => filterType === 'all' || m.itemType === filterType),
    [stockMovements, filterType],
  );

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Stock Valuation & Movement Ledger"
        subtitle="Real-time Raw Material + Finished Goods Valuation and Complete IN/OUT Audit Trail"
      />

      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <KpiCard label="Raw Material Value" value={`₹${valuation.rawStockValue.toFixed(0)}`} tone="blue" />
        <KpiCard label="Finished Stock Value" value={`₹${valuation.finishedStockValue.toFixed(0)}`} sub={`${valuation.finishedStockUnits} units`} tone="teal" />
        <KpiCard label="Total Inventory Capital" value={`₹${valuation.totalInventoryValue.toFixed(0)}`} tone="emerald" />
        <KpiCard label="Low Stock Items" value={String(valuation.lowStockRawCount + valuation.lowStockFinishedCount)} tone="rose" />
      </div>

      <div className="flex gap-2">
        {(['all', 'finished', 'raw'] as const).map((t) => (
          <button
            key={t}
            type="button"
            onClick={() => setFilterType(t)}
            className={`rounded-lg px-3 py-1.5 text-xs font-bold capitalize ${
              filterType === t ? 'od-primary-bg text-white' : 'border border-slate-200 bg-white text-slate-700'
            }`}
          >
            {t}
          </button>
        ))}
      </div>

      <div className="overflow-hidden rounded-xl border border-slate-200 bg-white">
        <table className="w-full text-left text-xs">
          <thead className="border-b border-slate-200 bg-slate-50 text-[11px] uppercase text-slate-500">
            <tr>
              <th className="px-3 py-2.5">Date</th>
              <th className="px-3 py-2.5">Item</th>
              <th className="px-3 py-2.5">Unit / Branch</th>
              <th className="px-3 py-2.5">Type</th>
              <th className="px-3 py-2.5 text-right">Qty</th>
              <th className="px-3 py-2.5">Source / Notes</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-100">
            {movements.length === 0 ? (
              <tr>
                <td colSpan={6} className="py-10 text-center text-slate-400">
                  No stock movements recorded yet.
                </td>
              </tr>
            ) : (
              movements.slice(0, 120).map((m) => (
                <tr key={m.id}>
                  <td className="px-3 py-2 text-slate-500">{m.date.toLocaleDateString('en-IN')}</td>
                  <td className="px-3 py-2 font-semibold text-slate-900">
                    {m.itemName} {m.packLabel && `(${m.packLabel})`}
                  </td>
                  <td className="px-3 py-2 text-slate-500">{m.unitName || '-'}</td>
                  <td className="px-3 py-2">
                    <StatusBadge label={m.direction} tone={m.direction === 'IN' ? 'green' : 'amber'} />
                  </td>
                  <td className="px-3 py-2 text-right font-bold">
                    {m.direction === 'IN' ? '+' : '-'}
                    {m.qty} {m.unit}
                  </td>
                  <td className="px-3 py-2 text-slate-600">{m.notes || m.sourceType}</td>
                </tr>
              ))
            )}
          </tbody>
        </table>
      </div>
    </div>
  );
};

// ============================================================================
// 5. Branch Transfers & Unit Replenishment Production Requests Screen
// ============================================================================
export const BranchTransfersScreen: React.FC = () => {
  const {
    profile,
    products,
    businessUnits,
    stockTransfers,
    productionRequests,
    activeEmail,
    assignedUnit,
    allocateNextVoucherNumber,
    saveStockTransfer,
    dispatchStockTransfer,
    receiveStockTransfer,
    cancelStockTransfer,
    saveProductionRequest,
    updateProductionRequestStatus,
    showToast,
  } = useDataStore();

  const activeUnits = useMemo(() => businessUnits.filter((u) => !u.isDeleted && u.active), [businessUnits]);
  const activeProds = useMemo(() => products.filter((p) => !p.isDeleted && p.active), [products]);
  const activeTransfers = useMemo(() => stockTransfers.filter((t) => !t.isDeleted), [stockTransfers]);
  const activeReqs = useMemo(() => productionRequests.filter((r) => !r.isDeleted), [productionRequests]);

  const [tab, setTab] = useState<'transfers' | 'requests'>('transfers');
  const [transferModal, setTransferModal] = useState(false);
  const [reqModal, setReqModal] = useState(false);

  const [fromUnitId, setFromUnitId] = useState(activeUnits[0]?.id || 'unit_main');
  const [toUnitId, setToUnitId] = useState(activeUnits[1]?.id || activeUnits[0]?.id || 'unit_main');
  const [vehicle, setVehicle] = useState('');
  const [tItems, setTItems] = useState<StockTransferItem[]>([]);
  const [dispatchNow, setDispatchNow] = useState(true);

  const [reqUnitId, setReqUnitId] = useState(assignedUnit?.id || activeUnits[0]?.id || 'unit_main');
  const [reqPriority, setReqPriority] = useState<'normal' | 'urgent'>('normal');
  const [reqNotes, setReqNotes] = useState('');
  const [reqItems, setReqItems] = useState<ProductionRequestItem[]>([]);

  const [pdfPreview, setPdfPreview] = useState<GeneratedPdfResult | null>(null);
  const [transferAction, setTransferAction] = useState<{
    transfer: StockTransferModel;
    action: 'dispatch' | 'receive' | 'cancel';
  } | null>(null);
  const [reqStatusTarget, setReqStatusTarget] = useState<{
    req: ProductionRequestModel;
    status: ProductionRequestModel['status'];
  } | null>(null);
  const { isBusy, runLocked } = useActionLock();

  const handleSaveTransfer = async () => {
    if (fromUnitId === toUnitId) {
      showToast('Select two different units for stock transfer', true);
      return;
    }
    if (tItems.length === 0) {
      showToast('Add at least one item to transfer', true);
      return;
    }
    await runLocked('save_transfer', async () => {
      const now = new Date();
      const trNo = await allocateNextVoucherNumber('stock_transfer', now);
      const fromU = activeUnits.find((u) => u.id === fromUnitId);
      const toU = activeUnits.find((u) => u.id === toUnitId);
      const totalQty = tItems.reduce((s, i) => s + i.qty, 0);
      const totalValue = tItems.reduce((s, i) => s + i.qty * i.unitRate, 0);

      const tr: StockTransferModel = {
        id: '',
        transferNumber: trNo,
        transferDate: now,
        fromUnitId,
        fromUnitName: fromU?.name || fromUnitId,
        toUnitId,
        toUnitName: toU?.name || toUnitId,
        items: tItems,
        totalQty,
        totalValue,
        status: 'draft',
        vehicleOrCourier: vehicle,
        linkedRequestId: '',
        linkedRequestNumber: '',
        notes: '',
        sourceDeducted: false,
        destinationCredited: false,
        dispatchedAt: null,
        receivedAt: null,
        createdByEmail: activeEmail,
        isDeleted: false,
        deletedAt: null,
        createdAt: now,
      };
      await saveStockTransfer(tr, dispatchNow);
      showToast(`${trNo} ${dispatchNow ? 'dispatched' : 'saved as draft'}`);
      setTransferModal(false);
      setTItems([]);
    });
  };

  const handleSaveRequest = async () => {
    if (reqItems.length === 0) {
      showToast('Add at least one requested product', true);
      return;
    }
    await runLocked('save_request', async () => {
      const now = new Date();
      const reqNo = await allocateNextVoucherNumber('production_request', now);
      const u = activeUnits.find((x) => x.id === reqUnitId);
      const req: ProductionRequestModel = {
        id: '',
        requestNumber: reqNo,
        requestDate: now,
        neededByDate: new Date(now.getTime() + 3 * 86400000),
        unitId: reqUnitId,
        unitName: u?.name || reqUnitId,
        unitType: u?.unitType || 'retail',
        items: reqItems,
        priority: reqPriority,
        status: 'requested',
        linkedTransferId: '',
        linkedBatchIds: [],
        notes: reqNotes,
        requestedByEmail: activeEmail,
        isDeleted: false,
        deletedAt: null,
        createdAt: now,
      };
      await saveProductionRequest(req);
      showToast(`Production Request ${reqNo} raised`);
      setReqModal(false);
      setReqItems([]);
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Branch Stock Transfers & Unit Production Requests"
        subtitle="Move finished packs between Production HQ, Retail Outlets, Wholesale & Distributors with full audit logs"
        actions={
          <>
            <button
              type="button"
              onClick={() => setReqModal(true)}
              className="inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700"
            >
              <Boxes className="h-3.5 w-3.5" /> Raise Production Request
            </button>
            <button
              type="button"
              onClick={() => setTransferModal(true)}
              className="od-primary-bg inline-flex items-center gap-1 rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
            >
              <Truck className="h-3.5 w-3.5" /> New Stock Transfer
            </button>
          </>
        }
      />

      <div className="flex gap-2">
        <button
          type="button"
          onClick={() => setTab('transfers')}
          className={`rounded-lg px-3.5 py-1.5 text-xs font-bold ${
            tab === 'transfers' ? 'od-primary-bg text-white' : 'border border-slate-200 bg-white text-slate-700'
          }`}
        >
          Stock Transfers ({activeTransfers.length})
        </button>
        <button
          type="button"
          onClick={() => setTab('requests')}
          className={`rounded-lg px-3.5 py-1.5 text-xs font-bold ${
            tab === 'requests' ? 'od-primary-bg text-white' : 'border border-slate-200 bg-white text-slate-700'
          }`}
        >
          Unit Production Requests ({activeReqs.length})
        </button>
      </div>

      {tab === 'transfers' ? (
        <div className="space-y-2.5">
          {activeTransfers.length === 0 ? (
            <div className="rounded-xl border border-slate-200 bg-white py-12 text-center text-xs text-slate-400">
              No stock transfers yet.
            </div>
          ) : (
            activeTransfers.map((t) => (
              <div key={t.id} className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white p-3.5">
                <div className="space-y-1">
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="font-mono text-xs font-extrabold text-teal-800">{t.transferNumber}</span>
                    <span className="text-xs font-bold text-slate-800">
                      {t.fromUnitName} <ArrowRight className="inline h-3.5 w-3.5" /> {t.toUnitName}
                    </span>
                    <StatusBadge
                      label={t.status.toUpperCase()}
                      tone={t.status === 'received' ? 'green' : t.status === 'dispatched' ? 'amber' : t.status === 'cancelled' ? 'red' : 'slate'}
                    />
                  </div>
                  <div className="text-[11px] text-slate-500">
                    {t.transferDate.toLocaleDateString('en-IN')} · {t.totalQty} packs · Value ₹{t.totalValue.toFixed(0)}
                  </div>
                </div>
                <div className="flex flex-wrap gap-1.5">
                  <button
                    type="button"
                    onClick={async () => setPdfPreview(await generateStockTransferPdf(t, profile))}
                    className="rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-bold text-slate-700"
                  >
                    Note PDF
                  </button>
                  {t.status === 'draft' && (
                    <button
                      type="button"
                      onClick={() => setTransferAction({ transfer: t, action: 'dispatch' })}
                      className="od-primary-bg rounded-lg px-2.5 py-1 text-xs font-bold text-white"
                    >
                      <Send className="mr-1 inline h-3 w-3" /> Dispatch
                    </button>
                  )}
                  {t.status === 'dispatched' && (
                    <button
                      type="button"
                      onClick={() => setTransferAction({ transfer: t, action: 'receive' })}
                      className="rounded-lg bg-emerald-600 px-2.5 py-1 text-xs font-bold text-white"
                    >
                      <CheckCircle2 className="mr-1 inline h-3 w-3" /> Receive at Dest
                    </button>
                  )}
                  {(t.status === 'draft' || t.status === 'dispatched') && (
                    <button
                      type="button"
                      onClick={() => setTransferAction({ transfer: t, action: 'cancel' })}
                      className="rounded-lg border border-rose-200 px-2.5 py-1 text-xs font-bold text-rose-700"
                    >
                      Cancel
                    </button>
                  )}
                </div>
              </div>
            ))
          )}
        </div>
      ) : (
        <div className="space-y-2.5">
          {activeReqs.length === 0 ? (
            <div className="rounded-xl border border-slate-200 bg-white py-12 text-center text-xs text-slate-400">
              No unit production requests yet.
            </div>
          ) : (
            activeReqs.map((r) => (
              <div key={r.id} className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white p-3.5">
                <div className="space-y-1">
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="font-mono text-xs font-extrabold text-teal-800">{r.requestNumber}</span>
                    <span className="text-xs font-bold text-slate-900">{r.unitName}</span>
                    <StatusBadge label={r.priority.toUpperCase()} tone={r.priority === 'urgent' ? 'red' : 'slate'} />
                    <StatusBadge label={r.status.toUpperCase()} tone={r.status === 'received' ? 'green' : 'blue'} />
                  </div>
                  <div className="text-[11px] text-slate-600">
                    {r.items.map((it) => `${it.productName} (${it.packLabel}) × ${it.requestedQty}`).join(', ')}
                  </div>
                </div>
                <div className="flex gap-1.5">
                  <select
                    value={r.status}
                    onChange={(e) => {
                      const next = e.target.value as ProductionRequestModel['status'];
                      if (next !== r.status) {
                        setReqStatusTarget({ req: r, status: next });
                      }
                    }}
                    className="od-input w-40"
                  >
                    <option value="requested">Requested</option>
                    <option value="in_production">In Production</option>
                    <option value="dispatched">Dispatched</option>
                    <option value="received">Received</option>
                    <option value="cancelled">Cancelled</option>
                  </select>
                </div>
              </div>
            ))
          )}
        </div>
      )}

      {/* New Transfer Modal */}
      <Modal open={transferModal} onClose={() => setTransferModal(false)} title="New Branch Stock Transfer" maxWidth="max-w-xl">
        <div className="space-y-3 text-xs">
          <div className="grid grid-cols-2 gap-2">
            <div>
              <label className="mb-1 block font-semibold">From Unit</label>
              <select value={fromUnitId} onChange={(e) => setFromUnitId(e.target.value)} className="od-input">
                {activeUnits.map((u) => (
                  <option key={u.id} value={u.id}>
                    {u.name}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label className="mb-1 block font-semibold">To Unit</label>
              <select value={toUnitId} onChange={(e) => setToUnitId(e.target.value)} className="od-input">
                {activeUnits.map((u) => (
                  <option key={u.id} value={u.id}>
                    {u.name}
                  </option>
                ))}
              </select>
            </div>
          </div>
          <div>
            <label className="mb-1 block font-semibold">Vehicle / Courier Info</label>
            <input value={vehicle} onChange={(e) => setVehicle(e.target.value)} placeholder="Optional" className="od-input" />
          </div>
          <div className="flex max-h-36 flex-wrap gap-1.5 overflow-y-auto rounded-lg border border-slate-200 p-2">
            {activeProds.flatMap((p) =>
              p.packs.map((pk) => (
                <button
                  key={`${p.id}_${pk.label}`}
                  type="button"
                  onClick={() =>
                    setTItems((prev) => {
                      const idx = prev.findIndex((i) => i.productId === p.id && i.packLabel === pk.label);
                      if (idx >= 0) {
                        const next = [...prev];
                        next[idx] = { ...next[idx], qty: next[idx].qty + 1 };
                        return next;
                      }
                      return [
                        ...prev,
                        {
                          productId: p.id,
                          productName: p.name,
                          packLabel: pk.label,
                          qty: 1,
                          unitRate: pk.price,
                          unitCogs: pk.unitCogs,
                          hsnCode: p.hsnCode,
                        },
                      ];
                    })
                  }
                  className="rounded border border-slate-200 bg-slate-50 px-2 py-1 text-[11px] font-semibold"
                >
                  + {p.name} ({pk.label}) [Avail: {packStockForUnit(pk, fromUnitId)}]
                </button>
              )),
            )}
          </div>
          {tItems.length > 0 && (
            <div className="space-y-1.5 rounded-lg bg-slate-50 p-2.5">
              {tItems.map((it, idx) => (
                <div key={`${it.productId}_${it.packLabel}`} className="flex items-center justify-between">
                  <span>
                    {it.productName} ({it.packLabel})
                  </span>
                  <input
                    type="number"
                    min="1"
                    value={it.qty}
                    onChange={(e) => {
                      const q = Number(e.target.value) || 1;
                      setTItems((prev) => prev.map((x, i) => (i === idx ? { ...x, qty: q } : x)));
                    }}
                    className="od-input w-20 text-right"
                  />
                </div>
              ))}
            </div>
          )}
          <label className="flex items-center gap-2 font-semibold">
            <input type="checkbox" checked={dispatchNow} onChange={(e) => setDispatchNow(e.target.checked)} />
            Dispatch immediately (deduct stock from source unit now)
          </label>
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setTransferModal(false)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('save_transfer')}
              onClick={handleSaveTransfer}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('save_transfer') ? 'Saving...' : 'Save Transfer'}
            </button>
          </div>
        </div>
      </Modal>

      {/* New Production Request Modal */}
      <Modal open={reqModal} onClose={() => setReqModal(false)} title="Unit Production Replenishment Request" maxWidth="max-w-lg">
        <div className="space-y-3 text-xs">
          <div className="grid grid-cols-2 gap-2">
            <div>
              <label className="mb-1 block font-semibold">Requesting Unit</label>
              <select value={reqUnitId} onChange={(e) => setReqUnitId(e.target.value)} className="od-input">
                {activeUnits.map((u) => (
                  <option key={u.id} value={u.id}>
                    {u.name}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label className="mb-1 block font-semibold">Priority</label>
              <select value={reqPriority} onChange={(e) => setReqPriority(e.target.value as 'normal' | 'urgent')} className="od-input">
                <option value="normal">Normal</option>
                <option value="urgent">Urgent</option>
              </select>
            </div>
          </div>
          <div className="flex max-h-36 flex-wrap gap-1.5 overflow-y-auto rounded-lg border border-slate-200 p-2">
            {activeProds.flatMap((p) =>
              p.packs.map((pk) => (
                <button
                  key={`${p.id}_${pk.label}`}
                  type="button"
                  onClick={() =>
                    setReqItems((prev) => {
                      const idx = prev.findIndex((i) => i.productId === p.id && i.packLabel === pk.label);
                      if (idx >= 0) {
                        const next = [...prev];
                        next[idx] = { ...next[idx], requestedQty: next[idx].requestedQty + 10 };
                        return next;
                      }
                      return [
                        ...prev,
                        {
                          productId: p.id,
                          productName: p.name,
                          packLabel: pk.label,
                          requestedQty: 10,
                          fulfilledQty: 0,
                          notes: '',
                        },
                      ];
                    })
                  }
                  className="rounded border border-slate-200 bg-slate-50 px-2 py-1 text-[11px] font-semibold"
                >
                  + {p.name} ({pk.label})
                </button>
              )),
            )}
          </div>
          {reqItems.map((it, idx) => (
            <div key={`${it.productId}_${it.packLabel}`} className="flex items-center justify-between">
              <span>
                {it.productName} ({it.packLabel})
              </span>
              <input
                type="number"
                value={it.requestedQty}
                onChange={(e) =>
                  setReqItems((prev) =>
                    prev.map((x, i) => (i === idx ? { ...x, requestedQty: Number(e.target.value) || 1 } : x)),
                  )
                }
                className="od-input w-24 text-right"
              />
            </div>
          ))}
          <input value={reqNotes} onChange={(e) => setReqNotes(e.target.value)} placeholder="Notes for production kitchen" className="od-input" />
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setReqModal(false)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('save_request')}
              onClick={handleSaveRequest}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('save_request') ? 'Submitting...' : 'Submit Request'}
            </button>
          </div>
        </div>
      </Modal>

      <ConfirmDialog
        open={Boolean(transferAction)}
        title={
          transferAction?.action === 'cancel'
            ? `Cancel Transfer ${transferAction.transfer.transferNumber}?`
            : transferAction?.action === 'dispatch'
            ? `Dispatch ${transferAction.transfer.transferNumber}?`
            : `Receive ${transferAction?.transfer.transferNumber} at Destination?`
        }
        message={
          transferAction?.action === 'cancel'
            ? `Reverse dispatched stock back to ${transferAction.transfer.fromUnitName} and cancel transfer?`
            : transferAction?.action === 'dispatch'
            ? `Deduct ${transferAction.transfer.totalQty} packs from ${transferAction.transfer.fromUnitName}?`
            : `Credit ${transferAction?.transfer.totalQty} packs into ${transferAction?.transfer.toUnitName}?`
        }
        confirmLabel={
          transferAction?.action === 'cancel'
            ? 'Cancel Transfer'
            : transferAction?.action === 'dispatch'
            ? 'Dispatch Now'
            : 'Confirm Receipt'
        }
        danger={transferAction?.action === 'cancel'}
        onConfirm={async () => {
          if (!transferAction) return;
          if (transferAction.action === 'dispatch') {
            await dispatchStockTransfer(transferAction.transfer.id);
            showToast(`${transferAction.transfer.transferNumber} dispatched`);
          } else if (transferAction.action === 'receive') {
            await receiveStockTransfer(transferAction.transfer.id);
            showToast(`${transferAction.transfer.transferNumber} received at destination`);
          } else {
            await cancelStockTransfer(transferAction.transfer.id);
            showToast(`${transferAction.transfer.transferNumber} cancelled`);
          }
        }}
        onCancel={() => setTransferAction(null)}
      />

      <ConfirmDialog
        open={Boolean(reqStatusTarget)}
        title={`Update Request ${reqStatusTarget?.req.requestNumber}?`}
        message={`Change status from "${reqStatusTarget?.req.status}" to "${reqStatusTarget?.status}"?`}
        confirmLabel="Update Status"
        danger={reqStatusTarget?.status === 'cancelled'}
        onConfirm={async () => {
          if (!reqStatusTarget) return;
          await updateProductionRequestStatus(reqStatusTarget.req.id, reqStatusTarget.status);
          showToast(`Request ${reqStatusTarget.req.requestNumber} marked ${reqStatusTarget.status}`);
        }}
        onCancel={() => setReqStatusTarget(null)}
      />

      <PdfPreviewModal pdf={pdfPreview} onClose={() => setPdfPreview(null)} />
    </div>
  );
};
