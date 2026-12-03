const functions = require("firebase-functions/v1");
const admin = require("firebase-admin");

if (!admin.apps.length) {
    admin.initializeApp();
}

// 🌟 دالات استدعاء سريعة تمنع خطأ Timeout 10000 عند الرفع نهائياً
const getDb = () => admin.firestore();
const getMessaging = () => admin.messaging();
const FieldValue = admin.firestore.FieldValue;

// ==========================================
// دوال مساعدة
// ==========================================
function calculateDistance(lat1, lon1, lat2, lon2) {
    if (!lat1 || !lon1 || !lat2 || !lon2) return 9999;
    const R = 6371; 
    const dLat = (lat2 - lat1) * (Math.PI / 180);
    const dLon = (lon2 - lon1) * (Math.PI / 180);
    const a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
              Math.cos(lat1 * (Math.PI / 180)) * Math.cos(lat2 * (Math.PI / 180)) * 
              Math.sin(dLon / 2) * Math.sin(dLon / 2);
    const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    return R * c; 
}

function calculateRank(points) {
    if (points >= 90) return "ماسي 💎";
    if (points >= 80) return "ذهبي 🥇";
    if (points >= 70) return "فضي 🥈";
    if (points >= 50) return "برونزي 🥉";
    return "فني جديد 🌱";
}

// ==========================================
// 🔹 القسم الأول: دوال تطبيق الصيانة (للفنيين) 🔹
// ==========================================

exports.calculateCommissionOnAccept = functions.firestore
    .document('maintenance_requests/{requestId}')
    .onUpdate(async (change, context) => {
      const db = getDb();
      const newValue = change.after.data();
      const previousValue = change.before.data();

      if (newValue.status === 'accepted' && previousValue.status !== 'accepted') {
          const acceptedShopPhone = newValue.acceptedBy;
          const originalPrice = parseInt(newValue.originalOfferPrice || 0); 
          if (!acceptedShopPhone || originalPrice <= 0) return null;

          const appCommission = Math.floor(originalPrice * 0.10);
          try {
              const shopQuery = await db.collection('shops').where('phone', '==', acceptedShopPhone).get();
              if (!shopQuery.empty) {
                  await shopQuery.docs[0].ref.update({
                      commissionDues: FieldValue.increment(appCommission)
                  });
              }
          } catch (error) { console.error("خطأ في تحديث عمولة الصيانة:", error); }
      }
      return null;
    });

exports.notifyOnNewOffer = functions.firestore
    .document('maintenance_requests/{requestId}/offers/{offerId}')
    .onCreate(async (snap, context) => {
        const db = getDb();
        const messaging = getMessaging();
        const offerData = snap.data();
        const requestDoc = await db.collection('maintenance_requests').doc(context.params.requestId).get();
        if (!requestDoc.exists || !requestDoc.data().fcmToken) return null;

        const payload = {
            notification: {
                title: 'عرض صيانة جديد! 📱',
                body: `قدم ${offerData.shopName || 'أحد المكاتب'} عرضاً لصيانة جهازك بسعر ${offerData.price} دينار.`
            },
            token: requestDoc.data().fcmToken
        };
        return messaging.send(payload).catch(e => console.log("خطأ في إرسال الإشعار:", e));
    });

exports.notifyOnDeviceReceived = functions.firestore
    .document('maintenance_requests/{requestId}')
    .onUpdate(async (change, context) => {
        const messaging = getMessaging();
        const newValue = change.after.data();
        if (newValue.isReceivedByShop === true && change.before.data().isReceivedByShop !== true) {
            if (!newValue.fcmToken) return null;
            const payload = {
                notification: {
                    title: 'تم استلام الجهاز! ✅',
                    body: 'قام الفني باستلام جهازك بنجاح، وهو الآن قيد الفحص والصيانة.'
                },
                token: newValue.fcmToken
            };
            return messaging.send(payload).catch(e => console.log("خطأ في إرسال الإشعار:", e));
        }
        return null;
    });

// ==========================================
// 🔹 القسم الثاني: دوال تطبيق الشركات والمعارض 🔹
// ==========================================

exports.onSystemNotification = functions.firestore
    .document("shop_notifications/{docId}")
    .onCreate(async (snap, context) => {
        const db = getDb();
        const messaging = getMessaging();
        const data = snap.data();
        if (!data.shopPhone) return null;

        const shopSnap = await db.collection('shops').where('phone', '==', data.shopPhone).get();
        if (shopSnap.empty || !shopSnap.docs[0].data().fcmToken) return null;

        const message = {
            notification: { 
                title: data.title || 'إشعار جديد', 
                body: data.body || 'يوجد تحديث جديد في حسابك'
            },
            data: { 
                click_action: "FLUTTER_NOTIFICATION_CLICK", 
                type: data.type || "system" 
            },
            token: shopSnap.docs[0].data().fcmToken
        };
        return messaging.send(message).catch(e => console.log("خطأ:", e));
    });

exports.onNewCompanyOrder = functions.firestore
    .document("market_orders/{orderId}") 
    .onCreate(async (snap, context) => {
        const db = getDb();
        const messaging = getMessaging();
        const data = snap.data();
        
        const traderPhone = data.shopId || data.shopPhone || data.companyPhone || data.traderPhone || data.sellerPhone; 
        if (!traderPhone) return null;

        const traderSnap = await db.collection('shops').where('phone', '==', traderPhone).get();
        if (traderSnap.empty || !traderSnap.docs[0].data().fcmToken) return null;

        const customerName = data.customerName || data.technicianName || 'زبون جديد';
        const isInstallment = data.orderType === 'installment';
        const paymentTypeStr = isInstallment ? 'بالأقساط' : 'نقداً';
        const titleStr = isInstallment ? "🛒 طلب شراء (أقساط)!" : "🛒 طلب شراء (نقدي)!";

        const message = {
            notification: { 
                title: titleStr, 
                body: `الزبون (${customerName}) أرسل طلب شراء جديد ${paymentTypeStr}. افتح التطبيق للتفاصيل.`
            },
            data: { click_action: "FLUTTER_NOTIFICATION_CLICK", type: "new_company_order" },
            android: {
                priority: "high",
                notification: { sound: "default", channelId: "high_importance_channel" }
            },
            token: traderSnap.docs[0].data().fcmToken
        };
        return messaging.send(message).catch(e => console.log("خطأ:", e));
    });

exports.onCompanyNotification = functions.firestore
    .document("company_notifications/{docId}")
    .onCreate(async (snap, context) => {
        const db = getDb();
        const messaging = getMessaging();
        const data = snap.data();
        if (!data.shopPhone) return null;

        const shopSnap = await db.collection('shops').where('phone', '==', data.shopPhone).limit(1).get();
        if (shopSnap.empty || !shopSnap.docs[0].data().fcmToken) return null;

        const message = {
            notification: { 
                title: data.title || "⚠️ تنبيه نفاذ كمية", 
                body: data.body || "هناك أداة أو قطعة نفدت كميتها بالكامل."
            },
            data: { 
                click_action: "FLUTTER_NOTIFICATION_CLICK", 
                type: data.type || "stock_empty",
                targetId: data.targetId || "",
                tabIndex: data.tabIndex ? String(data.tabIndex) : "0"
            },
            android: {
                priority: "high",
                notification: { sound: "default", channelId: "high_importance_channel" }
            },
            token: shopSnap.docs[0].data().fcmToken
        };
        return messaging.send(message).catch(e => console.log("خطأ:", e));
    });

exports.calculateCompanyCommissionOnOrder = functions.firestore
    .document("market_orders/{orderId}")
    .onCreate(async (snap, context) => {
        const db = getDb();
        const orderData = snap.data();
        if (!orderData) return null;

        const price = Number(orderData.price) || 0;
        const companyPhone = orderData.companyPhone || orderData.traderPhone || orderData.sellerPhone || orderData.shopPhone; 
        const requestedQty = Number(orderData.quantity) || 1;

        if (price <= 0 || !companyPhone) return null;

        const totalPrice = price * requestedQty;
        const commissionAmount = totalPrice * 0.10; 

        try {
            const companyQuery = await db.collection('shops').where('phone', '==', companyPhone).limit(1).get();
            if (!companyQuery.empty) {
                const companyDocRef = companyQuery.docs[0].ref;

                await db.runTransaction(async (transaction) => {
                    const companyDoc = await transaction.get(companyDocRef);
                    const companyData = companyDoc.data();

                    let currentBalance = companyData.balance || 0; 
                    let currentDebt = companyData.commissionDues || 0; 

                    let deductedFromBalance = 0;
                    let addedToDebt = 0;

                    if (currentBalance >= commissionAmount) {
                        currentBalance -= commissionAmount;
                        deductedFromBalance = commissionAmount;
                    } else {
                        deductedFromBalance = currentBalance;
                        addedToDebt = commissionAmount - currentBalance;
                        currentBalance = 0; 
                        currentDebt += addedToDebt; 
                    }

                    let isDebtLimitReached = companyData.isDebtLimitReached || false;
                    if (currentDebt >= 50000) {
                        isDebtLimitReached = true;
                    }

                    transaction.update(companyDocRef, {
                        balance: currentBalance,
                        commissionDues: currentDebt,
                        isDebtLimitReached: isDebtLimitReached,
                        updatedAt: FieldValue.serverTimestamp()
                    });

                    const financialRecordRef = companyDocRef.collection('financial_records').doc();
                    transaction.set(financialRecordRef, {
                        orderId: context.params.orderId,
                        type: 'company_order_commission',
                        partName: orderData.partName || 'قطعة غيار/أداة',
                        totalPrice: totalPrice,
                        totalCommission: commissionAmount,
                        deductedFromBalance: deductedFromBalance,
                        addedToDebt: addedToDebt,
                        createdAt: FieldValue.serverTimestamp()
                    });
                });
            }
        } catch (error) { console.error('خطأ أثناء تحديث الفاتورة:', error); }
        return null;
    });

// ==========================================
// 🔹 القسم الثالث: دوال نظام الأقساط 🔹
// ==========================================

exports.checkOverdueInstallments = functions.pubsub
    .schedule('* * * * *')
    .timeZone('Asia/Baghdad')
    .onRun(async (context) => {
        const db = getDb();
        const now = new Date();

        try {
            const ordersSnapshot = await db.collection('market_orders').get();

            for (const doc of ordersSnapshot.docs) {
                const orderData = doc.data();

                // 🌟 فحص التأخير يعمل على طلبات الأقساط المجهزة فقط ويتجاهل النقدي تماماً
                const isInstallmentOrder = orderData.orderType === 'installment' || orderData.isInstallment === true;
                if (orderData.status !== 'prepared' || !isInstallmentOrder) {
                    continue; 
                }

                const items = orderData.items || [];
                const createdAt = orderData.createdAt;

                if (!createdAt || items.length === 0) continue;
                const startDate = createdAt.toDate();
                
                const firstInstMinutes = parseInt(orderData.installmentDueMinutes) || parseInt(orderData.installmentDueDay) || 1;

                let hasOverdue = false;
                let overdueMessages = [];
                let overdueItemNames = [];
                let needsUpdate = false; 

                items.forEach((item, itemIndex) => {
                    const monthsCount = parseInt(item.monthsCount) || 1;
                    const paidMonths = item.paidMonths || [];
                    const notifiedMonths = item.notifiedMonths || new Array(monthsCount).fill(false);
                    const currentItemName = item.name || item.toolName || item.partName || 'الجهاز';

                    for (let i = 0; i < monthsCount; i++) {
                        if (paidMonths[i] !== true && notifiedMonths[i] !== true) {
                            
                            const additionalMinutes = firstInstMinutes + (i * 5);
                            const dueDate = new Date(startDate.getTime() + (additionalMinutes * 60000));

                            if (now > dueDate) {
                                hasOverdue = true;
                                overdueMessages.push(`القطعة: ${currentItemName} (قسط الشهر ${i + 1})`);
                                
                                const itemWithMonth = `${currentItemName} (الشهر ${i + 1})`;
                                if (!overdueItemNames.includes(itemWithMonth)) {
                                    overdueItemNames.push(itemWithMonth);
                                }
                                
                                notifiedMonths[i] = true; 
                                needsUpdate = true;
                            }
                        }
                    }
                    items[itemIndex].notifiedMonths = notifiedMonths;
                });

                if (hasOverdue) {
                    const customerName = orderData.customerName || 'زبون';
                    const customerPhone = orderData.customerPhone;
                    const shopPhone = orderData.shopId || orderData.shopPhone || orderData.traderPhone || orderData.sellerPhone || orderData.companyPhone; 

                    const notificationBody = `الزبون (${customerName}) تأخر في السداد:\n${overdueMessages.join('\n')}`;

                    if (shopPhone) {
                        await db.collection('company_notifications').add({
                            shopPhone: shopPhone, 
                            title: `⚠️ قسط متأخر!`, 
                            body: notificationBody, 
                            type: "overdue_installment", 
                            orderId: doc.id, 
                            createdAt: FieldValue.serverTimestamp()
                        });
                    }

                    if (customerPhone) {
                        const finalItemNames = overdueItemNames.join(' و ');
                        await db.collection('customer_notifications').add({
                            customerPhone: customerPhone,
                            title: "تذكير بقسط مستحق ⚠️",
                            body: `عزيزي ${customerName}، يرجى تسديد القسط المستحق الخاص بـ (${finalItemNames}).`,
                            type: "installment_delay", 
                            orderId: doc.id,
                            createdAt: FieldValue.serverTimestamp()
                        });
                    }

                    if (needsUpdate) {
                        await db.collection('market_orders').doc(doc.id).update({
                            items: items
                        });
                    }
                }
            }
        } catch (error) {
            console.error("خطأ عام في الأقساط:", error);
        }
        return null;
    });

// ==========================================
// 🔹 القسم الرابع: إشعارات تطبيق الزبون 🔹
// ==========================================

exports.onCustomerNotification = functions.firestore
    .document("customer_notifications/{docId}")
    .onCreate(async (snap, context) => {
        const db = getDb();
        const messaging = getMessaging();
        const data = snap.data();
        const customerPhone = data.customerPhone;

        if (!customerPhone) return null;

        try {
            const userSnap = await db.collection('users').where('phone', '==', customerPhone).limit(1).get();
            
            if (userSnap.empty || !userSnap.docs[0].data().fcmToken) {
                console.log(`لم يتم العثور على توكن للزبون: ${customerPhone}`);
                return null;
            }

            const userToken = userSnap.docs[0].data().fcmToken;

            const message = {
                notification: {
                    title: data.title || 'تنبيه جديد',
                    body: data.body || 'لديك تحديث جديد في التطبيق'
                },
                data: {
                    click_action: "FLUTTER_NOTIFICATION_CLICK",
                    type: data.type || "system",
                    orderId: data.orderId || ""
                },
                android: {
                    priority: "high",
                    notification: { sound: "default", channelId: "high_importance_channel" }
                },
                token: userToken
            };

            await messaging.send(message);
            console.log(`تم إرسال الإشعار بنجاح للزبون: ${customerPhone}`);
            
        } catch (error) {
            console.error("خطأ في إرسال إشعار الزبون:", error);
        }
        
        return null;
    });

// ==========================================
// 🔹 القسم الخامس: دوال التنظيف والقناص 🔹
// ==========================================

exports.cleanupNotificationsOnOrderDelete = functions.firestore
    .document("market_orders/{orderId}")
    .onDelete(async (snap, context) => {
        const db = getDb();
        const deletedOrderId = context.params.orderId;
        try {
            const batch = db.batch();

            const customerNotifs = await db.collection('customer_notifications')
                .where('orderId', '==', deletedOrderId).get();
            
            customerNotifs.forEach(doc => batch.delete(doc.ref));

            const companyNotifs = await db.collection('company_notifications')
                .where('orderId', '==', deletedOrderId).get();
            
            companyNotifs.forEach(doc => batch.delete(doc.ref));

            if (!customerNotifs.empty || !companyNotifs.empty) {
                await batch.commit();
                console.log(`تم تنظيف الإشعارات المرتبطة بالطلب المحذوف: ${deletedOrderId}`);
            }
        } catch (error) {
            console.error("خطأ أثناء تنظيف الإشعارات:", error);
        }
        return null;
    });

exports.removeDelayNotificationOnPayment = functions.firestore
    .document("market_orders/{orderId}")
    .onUpdate(async (change, context) => {
        const db = getDb();
        const beforeItems = change.before.data().items || [];
        const afterItems = change.after.data().items || [];

        let newlyPaidMonths = []; 

        for (let i = 0; i < afterItems.length; i++) {
            const beforePaid = beforeItems[i]?.paidMonths || [];
            const afterPaid = afterItems[i]?.paidMonths || [];
            
            const maxMonths = Math.max(beforePaid.length, afterPaid.length);
            for (let j = 0; j < maxMonths; j++) {
                if (afterPaid[j] === true && beforePaid[j] !== true) {
                    newlyPaidMonths.push(j + 1); 
                }
            }
        }

        if (newlyPaidMonths.length > 0) {
            const orderId = context.params.orderId;
            const batch = db.batch();
            let deletedCount = 0;

            const customerNotifsSnap = await db.collection('customer_notifications')
                .where('orderId', '==', orderId)
                .where('type', '==', 'installment_delay')
                .get();
            
            customerNotifsSnap.forEach(doc => {
                const bodyText = doc.data().body || '';
                const matchFound = newlyPaidMonths.some(monthNum => bodyText.includes(`الشهر ${monthNum}`));
                if (matchFound) {
                    batch.delete(doc.ref);
                    deletedCount++;
                }
            });

            const companyNotifsSnap = await db.collection('company_notifications')
                .where('orderId', '==', orderId)
                .where('type', '==', 'overdue_installment')
                .get();
            
            companyNotifsSnap.forEach(doc => {
                const bodyText = doc.data().body || '';
                const matchFound = newlyPaidMonths.some(monthNum => bodyText.includes(`الشهر ${monthNum}`));
                if (matchFound) {
                    batch.delete(doc.ref);
                    deletedCount++;
                }
            });

            if (deletedCount > 0) {
                await batch.commit();
                console.log(`تم مسح إشعارات التأخير للأشهر (${newlyPaidMonths.join(',')}) للطلب ${orderId}`);
            }
        }
        return null;
    });

// ==========================================
// 🔹 القسم السادس: دالة خصم المخزون التلقائي 🔹
// ==========================================

exports.deductInventoryOnOrderPrepared = functions.firestore
    .document("market_orders/{orderId}")
    .onWrite(async (change, context) => {
        const db = getDb();
        const beforeData = change.before.exists ? change.before.data() : null;
        const afterData = change.after.exists ? change.after.data() : null;

        if (!afterData) return null;

        const isNowPrepared = afterData.status === 'prepared';
        const wasPrepared = beforeData ? beforeData.status === 'prepared' : false;

        if (isNowPrepared && !wasPrepared) {
            const items = afterData.items || [];
            const shopPhone = afterData.shopId || afterData.shopPhone || afterData.companyPhone || afterData.traderPhone || afterData.sellerPhone;

            if (!shopPhone || items.length === 0) return null;

            const batch = db.batch();
            let needsCommit = false;

            for (const item of items) {
                const itemName = item.name || item.toolName || item.partName;
                const qtyBought = parseInt(item.quantity) || 1; 
                // 🌟 يدعم offerId الخاص بطلبات النقدي والأقساط
                const partId = item.offerId || item.partId || item.toolId || item.id;

                if (itemName) {
                    let targetDocId = partId;
                    
                    if (!targetDocId) {
                        const offersSnap = await db.collection('market_offers')
                            .where('phoneNumber', '==', shopPhone)
                            .where('partName', '==', itemName)
                            .limit(1).get();
                        
                        if (!offersSnap.empty) {
                            targetDocId = offersSnap.docs[0].id;
                        }
                    }

                    if (targetDocId) {
                        const offerRef = db.collection('market_offers').doc(targetDocId);
                        const invRef = db.collection('tools_inventory').doc(targetDocId);
                        
                        const offerDoc = await offerRef.get();
                        
                        if (offerDoc.exists) {
                            const offerData = offerDoc.data();
                            const currentQty = parseInt(offerData.quantity) || 0;
                            // 🌟 حماية صارمة: لا ينزل الرقم تحت الصفر (-1) أبداً
                            const newQty = Math.max(0, currentQty - qtyBought);

                            // 🌟 جلب المنشور الحالي + أي منشور توأم له (نقدي/أقساط) لنفس الجهاز في نفس المحل
                            const targetIdsToSync = new Set([targetDocId]);
                            const offerToolName = (offerData.toolName || offerData.partName || '').toString().trim();

                            if (offerData.syncGroupId) {
                                const linkedSnap = await db.collection('market_offers')
                                    .where('phoneNumber', '==', shopPhone)
                                    .where('syncGroupId', '==', offerData.syncGroupId)
                                    .get();
                                linkedSnap.forEach(d => targetIdsToSync.add(d.id));
                            } else if (offerToolName) {
                                const linkedSnap = await db.collection('market_offers')
                                    .where('phoneNumber', '==', shopPhone)
                                    .where('toolName', '==', offerToolName)
                                    .get();
                                linkedSnap.forEach(d => targetIdsToSync.add(d.id));
                            }

                            for (const syncId of targetIdsToSync) {
                                batch.set(db.collection('market_offers').doc(syncId), { quantity: newQty }, { merge: true });
                                batch.set(db.collection('tools_inventory').doc(syncId), { quantity: newQty }, { merge: true });
                                if (newQty <= 0) {
                                    batch.delete(db.collection('spare_parts_new').doc(syncId));
                                }
                            }

                            if (newQty <= 0) {
                                const isAccessoryItem = offerData.isAccessory === true;

                                batch.set(db.collection('company_notifications').doc(), {
                                    title: '⚠️ نفاد كمية قطعة',
                                    body: `القطعة (${itemName}) نفدت وأصبح عددها صفر بعد بيع ${qtyBought} قطعة للزبون.`,
                                    shopPhone: shopPhone,
                                    partName: itemName,
                                    tabIndex: isAccessoryItem ? 1 : 0,
                                    targetId: targetDocId,
                                    type: 'stock_empty',
                                    createdAt: FieldValue.serverTimestamp(),
                                });
                            }
                            needsCommit = true;
                        }
                    }
                }
            }

            if (needsCommit) {
                await batch.commit();
                console.log(`تم خصم المخزون بنجاح للطلب المجهز: ${context.params.orderId}`);
            }
        }
        
        return null;
    });